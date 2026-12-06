"""Read-only iOS artifact verifier. Run from any directory with Python 3.9+."""
import argparse
import hashlib
import io
import json
import plistlib
import re
import stat
import struct
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parent
APP = "Payload/AngelAuraAmethyst.app/"
EXEC = "AngelAuraAmethyst"
ID = "org.angelauramc.amethyst"
MODES = {"ipa": ".ipa", "tipa": "-trollstore.tipa"}
VERSIONS = [8, 17, 21, 25]
SPECIAL = {1: "Info.plist", 3: "_CodeSignature/CodeResources"}
EXPECTED_JARS = {
    "launcher": "net/kdt/pojavlaunch/PojavLauncher.class",
    "lwjgl": "org/lwjgl/util/spvc/Spvc.class",
    "patchjna_agent": "com/sun/jna/Platform.class.patch",
}


def check(ok, message):
    if not ok:
        raise ValueError(message)


def file_hash(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def signature(binary, archive, profile):
    magic, cpu, _, filetype, count, size, _, _ = struct.unpack_from("<8I", binary)
    check((magic, cpu, filetype) == (0xfeedfacf, 0x0100000c, 2), "Expected arm64 Mach-O executable")
    offset, cs, platform, text_hash = 32, None, None, None
    for _ in range(count):
        cmd, length = struct.unpack_from("<II", binary, offset)
        check(8 <= length <= 32 + size - offset, "Invalid Mach-O load command")
        if cmd == 0x1d:
            start, sig_size = struct.unpack_from("<II", binary, offset + 8)
            check(start + sig_size <= len(binary), "Truncated signature")
            cs = binary[start:start + sig_size]
        if cmd == 0x32:
            platform = struct.unpack_from("<I", binary, offset + 8)[0]
        if cmd == 0x19:
            sections = struct.unpack_from("<I", binary, offset + 64)[0]
            for i in range(sections):
                n = offset + 72 + 80 * i
                section = binary[n:n+16].rstrip(b"\x00")
                segment = binary[n+16:n+32].rstrip(b"\x00")
                if (segment, section) == (b"__TEXT", b"__text"):
                    byte_count, first = struct.unpack_from("<QI", binary, n + 40)
                    check(0 < byte_count <= len(binary) - first, "Missing executable code")
                    text_hash = hashlib.sha256(binary[first:first + byte_count]).hexdigest()
        offset += length
    check(platform == 2 and cs and text_hash, "Expected iOS code and signature regions")
    magic, total, count = struct.unpack_from(">III", cs)
    check(magic == 0xfade0cc0 and total <= len(cs), "Invalid embedded signature")
    blobs = {}
    for i in range(count):
        tag, loc = struct.unpack_from(">II", cs, 12 + 8 * i)
        length = struct.unpack_from(">I", cs, loc + 4)[0]
        check(tag not in blobs and 8 <= length <= total - loc, "Invalid signature component")
        blobs[tag] = cs[loc:loc + length]
    check(5 in blobs and 7 in blobs and 0 in blobs, "Missing entitlement or code directory")
    parsed = plistlib.loads(blobs[5][8:])
    check(parsed == plistlib.loads(profile, fmt=plistlib.FMT_XML), "Packaged entitlements differ from variant source")
    directories = []
    for tag, block in blobs.items():
        if struct.unpack_from(">I", block)[0] != 0xfade0c02:
            continue
        _, _, hashes, _, n_special, n_pages, limit, width, kind, _, power = struct.unpack_from(">7I4B", block, 8)
        digest = {1: hashlib.sha1, 2: hashlib.sha256}[kind]
        page = 1 << power
        check(limit == start and n_pages == (limit + page - 1) // page, "Signature has incomplete executable coverage")
        check(width == digest().digest_size and hashes + n_pages * width <= len(block), "Malformed page hash table")
        for n in range(n_pages):
            expected = block[hashes + width*n:hashes + width*(n+1)]
            check(digest(binary[n*page:min(limit,(n+1)*page)]).digest() == expected,
                  f"Signature code-page hash mismatch at page {n}")
        bound = []
        for n in range(1, n_special + 1):
            expected = block[hashes-n*width:hashes-(n-1)*width]
            if not any(expected):
                continue
            content = archive.read(APP + SPECIAL[n]) if n in SPECIAL else blobs.get(n)
            check(content is not None and digest(content).digest() == expected, f"Signature slot {n} mismatch")
            bound.append(n)
        check({2, 5, 7}.issubset(bound), "Requirements and entitlements must be covered by the signature")
        directories.append({"algorithm": digest().name, "pages_verified": n_pages, "bound_slots": bound})
    check(any(d["algorithm"] == "sha256" for d in directories), "Missing SHA-256 code-page signature")
    return {
        "platform": "arm64 iOS", "executable_sha256": hashlib.sha256(binary).hexdigest(),
        "text_sha256": text_hash, "profile_matches_source": True,
        "cms_payload_present": len(blobs.get(0x10000, b"")) > 8, "code_directories": directories,
    }


def notice_sources(repo):
    notices = {"Acknowledgements/LICENSE": repo/"LICENSE", "Acknowledgements/README.md": repo/"README.md",
               "licenses/LWJGL.txt": repo/"Natives/resources/licenses/LWJGL.txt"}
    for dep in ["AFNetworking", "DBNumberedSlider", "MobileGlues", "fishhook"]:
        notices[f"Acknowledgements/{dep}-LICENSE"] = repo/"Natives/external"/dep/"LICENSE"
    result = {name: file_hash(path) for name, path in notices.items()}
    spv = repo/"Natives/external/MobileGlues/MobileGlues-cpp/3rdparty/SPIRV-Cross/LICENSE"
    # Upstream Khronos SPIRV-Cross license at the MobileGlues submodule pin a0fba56.
    result["licenses/SPIRV-Cross.txt"] = file_hash(spv) if spv.is_file() else (
        "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30")
    return result


def check_archive(path, repo, notices, slim, mode, legacy_forge):
    with ZipFile(path) as z:
        names = z.namelist()
        check(len(names) == len(set(names)), "Duplicate ZIP members")
        check(all(n.startswith(APP) or n == "Payload/" for n in names), "Unexpected bundle layout")
        for member in z.infolist():
            if member.is_dir():
                check(z.read(member) == b"", "Nonempty ZIP directory entry")
        files = {i.filename[len(APP):]: i for i in z.infolist() if not i.is_dir()}
        info = plistlib.loads(z.read(APP+"Info.plist"))
        identity = {k: info.get(k) for k in ["CFBundleIdentifier", "CFBundleExecutable", "CFBundlePackageType",
                                             "CFBundleDisplayName", "CFBundleShortVersionString"]}
        check(list(identity.values()) == [ID, EXEC, "APPL", "Amethyst", "1.0"], "Unexpected bundle identity")
        check(files[EXEC].external_attr >> 16 & 0o111, "Main executable is not marked executable")
        profile = repo/("entitlements.sideload.xml" if mode == "ipa" else "entitlements.trollstore.xml")
        sig = signature(z.read(APP+EXEC), z, profile.read_bytes())
        envelope = plistlib.loads(z.read(APP+"_CodeSignature/CodeResources"))["files2"]
        missing = sorted(set(envelope)-set(files))
        check(all(name.startswith("java_runtimes/") and slim for name in missing), "Unexpected missing resource")
        check(set(files)-set(envelope) == {EXEC, "Info.plist", "_CodeSignature/CodeResources"},
              "Resource envelope missing packaged files")
        member_hashes = {}
        for name, member in files.items():
            # Reading to EOF verifies the ZIP CRC, including for symbolic-link members.
            raw = z.read(member)
            digest = hashlib.sha256(raw)
            member_hashes[name] = (digest.hexdigest(), member.external_attr >> 16)
            if name not in envelope:
                continue
            entry = envelope[name]
            if "symlink" in entry:
                check(stat.S_ISLNK(member.external_attr >> 16) and raw == entry["symlink"].encode(),
                      f"Incorrect resource symlink {name}")
            else:
                check(entry["hash2"] == digest.digest(), f"Resource SHA-256 mismatch for {name}")
                if "hash" in entry:
                    check(entry["hash"] == hashlib.sha1(raw).digest(), f"Resource SHA-1 mismatch for {name}")
        for name, expected in notices.items():
            check(member_hashes[name][0] == expected, f"Attribution file differs from source: {name}")
        bytecode = {}
        for jar_name, required_class in EXPECTED_JARS.items():
            with ZipFile(io.BytesIO(z.read(APP+f"libs/{jar_name}.jar"))) as jar:
                check(len(jar.namelist()) == len(set(jar.namelist())), f"Duplicate entries in {jar_name}.jar")
                check(jar.read(required_class).startswith(b"\xca\xfe\xba\xbe"), f"Missing code in {jar_name}.jar")
                digests = hashlib.sha256()
                for i in sorted((i for i in jar.infolist() if not i.is_dir()), key=lambda i: i.filename):
                    raw = jar.read(i)
                    check(not i.filename.endswith(".class") or raw.startswith(b"\xca\xfe\xba\xbe"),
                          f"Invalid class file {i.filename}")
                    digests.update(i.filename.encode() + b"\0" + hashlib.sha256(raw).digest())
                bytecode[jar_name] = digests.hexdigest()
                if legacy_forge and jar_name == "launcher":
                    tools = jar.read("net/kdt/pojavlaunch/Tools.class")
                    dep = jar.read("net/kdt/pojavlaunch/value/DependentLibrary$LibraryDownloads.class")
                    check(b"configureGameClassLoader" in tools and b"classifiers" in dep, "Missing final Forge fix markers")
        check(member_hashes["Frameworks/libspirv-cross.dylib"], "Missing SPIRV-Cross binary")
        runtime_members = {name for name in files if name.startswith("java_runtimes/")}
        versions = {}
        if slim:
            check(not runtime_members, "Slim archive contains runtime files")
        else:
            check({n.split("/")[1] for n in runtime_members} == {f"java-{n}-openjdk" for n in VERSIONS},
                  "Incorrect set of included runtimes")
            for v in VERSIONS:
                base = f"java_runtimes/java-{v}-openjdk/"
                version = re.search(rb'^JAVA_VERSION="([^"]+)"', z.read(APP+base+"release"), re.M)[1].decode()
                check(version.startswith("1.8.") if v == 8 else re.match(rf"^{v}(\.|-|$)", version),
                      f"Wrong version inside Java {v}")
                paths = ["lib/server/libjvm.dylib", "lib/libjava.dylib",
                         "lib/jli/libjli.dylib" if v == 8 else "lib/libjli.dylib", "lib/rt.jar" if v == 8 else "lib/modules"]
                for name in paths:
                    i = files[base+name]
                    check(i.file_size > 0 and not stat.S_ISLNK(i.external_attr >> 16), f"Incomplete Java runtime: {v}/{name}")
                versions[v] = version
        return {"sha256": file_hash(path), "bytes": path.stat().st_size, "zip_entries_crc_verified": len(names), "payload_files": len(files),
                "bundle": identity, "main_executable": sig, "jar_content_sha256": bytecode,
                "matched_notice_files": sorted(notices), "java_versions": versions,
                "resource_entries_verified": len(envelope)-len(missing),
                "resource_entries_for_omitted_runtimes": len(missing)}, member_hashes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--repo", type=Path, default=ROOT/"launcher", help="Matching source checkout with direct submodules")
    parser.add_argument("--require-forge-fix", action="store_true", help="Require the newly compiled legacy Forge fix")
    parser.add_argument("--strict-resources", action="store_true", help="Fail for stale entries for removed runtimes")
    args = parser.parse_args()
    result, members = {}, {}
    notices = notice_sources(args.repo)
    for mode, suffix in MODES.items():
        for slim in (False, True):
            name = f"{ID}{'.slimmed' if slim else ''}-1.0-ios{suffix}"
            try:
                result[name], members[(mode, slim)] = check_archive(args.directory/name, args.repo, notices, slim, mode, args.require_forge_fix)
            except Exception as exc:
                raise SystemExit(f"{name}: {exc}") from exc
    for mode in MODES:
        full, slim = members[(mode, False)], members[(mode, True)]
        check(set(slim) == {n for n in full if not n.startswith("java_runtimes/")}, "Slim file set differs outside runtimes")
        changed = [name for name in slim if full[name] != slim[name]]
        check(set(changed).issubset({EXEC, "_CodeSignature/CodeResources"}), f"Unexpected full/slim differences: {changed}")
        pkg = lambda slim: result[f"{ID}{'.slimmed' if slim else ''}-1.0-ios{MODES[mode]}"]
        check(pkg(True)["main_executable"]["text_sha256"] == pkg(False)["main_executable"]["text_sha256"],
              "Slim and full variants differ in executable instructions")
    a,b = members[("ipa", False)], members[("tipa", False)]
    check(set(a) == set(b), "IPA/TIPA file sets differ")
    changed = sorted(name for name in a if a[name] != b[name])
    check(EXEC in changed, "IPA and TIPA executables are unexpectedly identical")
    check(not any(p.startswith("java_runtimes/") for p in changed), "Runtime differences between install variants")
    check(len({r["sha256"] for r in result.values()}) == 4, "Duplicate package digests")
    check(all(r["jar_content_sha256"] == next(iter(result.values()))["jar_content_sha256"] for r in result.values()),
          "Java contents differ across package variants")
    print(json.dumps({"packages": result, "full_ipa_tipa_differences": changed}, indent=2))
    if args.strict_resources and any(r["resource_entries_for_omitted_runtimes"] for r in result.values()):
        raise SystemExit("Slim resource envelope lists omitted Java runtime files.")


if __name__ == "__main__":
    main()
