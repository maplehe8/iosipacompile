#!/usr/bin/env python3
"""Drive a preinstalled production Amethyst simulator app through the normal XCTest UI."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
from xml.sax.saxutils import quoteattr

HOST = "org.amethyst.titleprobe.host"
RUNNER = "org.amethyst.titleprobe.tests"


def project(root, bundle, version, seconds):
    proj = root / "TitleProbe.xcodeproj"
    scheme_dir = proj / "xcshareddata/xcschemes"
    scheme_dir.mkdir(parents=True)
    (root / "Host.m").write_text('''#import <UIKit/UIKit.h>
@interface Host : UIResponder<UIApplicationDelegate> @end
@implementation Host @end
int main(int argc, char **argv) { @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(Host.class)); } }
''')
    shutil.copyfile(Path(__file__).with_name("TitleUITests.swift"), root / "TitleUITests.swift")
    (root / "Settings.swift").write_text(
        f'let titleBundleID = {json.dumps(bundle)}\nlet titleVersion = {json.dumps(version)}\nlet titleSeconds: Double = {seconds}\n'
    )
    keys = ("project", "group", "products", "host", "tests", "hostFile", "testFile", "settingsFile", "hostBuild",
            "testBuild", "settingsBuild", "app", "xctest", "hostSources", "testSources", "hostCfg", "testCfg",
            "projCfg", "hostList", "testList", "projList", "dep", "proxy")
    ids = {k: f"{i + 1:024X}" for i, k in enumerate(keys)}
    entries = []
    def add(key, content):
        entries.append(f"{ids[key]} = {{ {content} }};")
    def arr(*keys):
        return "(" + ", ".join(ids[k] for k in keys) + ")"
    def build(key, name, product, product_type, phase, cfg, deps):
        add(key, f'isa = PBXNativeTarget; buildConfigurationList = {ids[cfg]}; buildPhases = {arr(phase)}; buildRules = (); dependencies = {arr(*deps)}; name = {name}; productName = {name}; productReference = {ids[product]}; productType = "{product_type}";')
    add("project", f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 1600; TargetAttributes = {{ {ids["tests"]} = {{ TestTargetID = {ids["host"]}; }}; }}; }}; buildConfigurationList = {ids["projList"]}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; knownRegions = (en, Base); mainGroup = {ids["group"]}; productRefGroup = {ids["products"]}; projectDirPath = ""; projectRoot = ""; targets = {arr("host","tests")};')
    add("group", f'isa = PBXGroup; children = {arr("hostFile","testFile","settingsFile","products")}; sourceTree = "<group>";')
    add("products", f'isa = PBXGroup; children = {arr("app","xctest")}; name = Products; sourceTree = "<group>";')
    for key, file, typ in [("hostFile", "Host.m", "sourcecode.c.objc"), ("testFile", "TitleUITests.swift", "sourcecode.swift"), ("settingsFile", "Settings.swift", "sourcecode.swift")]:
        add(key, f'isa = PBXFileReference; lastKnownFileType = {typ}; path = {file}; sourceTree = "<group>";')
    for key, file, typ in [("app", "TitleHost.app", "wrapper.application"), ("xctest", "TitleUITests.xctest", "wrapper.cfbundle")]:
        add(key, f'isa = PBXFileReference; explicitFileType = {typ}; includeInIndex = 0; path = {file}; sourceTree = BUILT_PRODUCTS_DIR;')
    for dest, src in [("hostBuild","hostFile"),("testBuild","testFile"),("settingsBuild","settingsFile")]:
        add(dest, f'isa = PBXBuildFile; fileRef = {ids[src]};')
    for phase, files in [("hostSources",["hostBuild"]),("testSources",["testBuild","settingsBuild"])]:
        add(phase, f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {arr(*files)}; runOnlyForDeploymentPostprocessing = 0;')
    add("proxy", f'isa = PBXContainerItemProxy; containerPortal = {ids["project"]}; proxyType = 1; remoteGlobalIDString = {ids["host"]}; remoteInfo = TitleHost;')
    add("dep", f'isa = PBXTargetDependency; target = {ids["host"]}; targetProxy = {ids["proxy"]};')
    build("host","TitleHost","app","com.apple.product-type.application","hostSources","hostList",[])
    build("tests","TitleUITests","xctest","com.apple.product-type.bundle.ui-testing","testSources","testList",["dep"])
    for key, li, settings in [
        ("projCfg","projList",'SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 16.0; TARGETED_DEVICE_FAMILY = "1,2"; SWIFT_VERSION = 5.0; CLANG_ENABLE_MODULES = YES; CLANG_ENABLE_OBJC_ARC = YES;'),
        ("hostCfg","hostList",f'PRODUCT_BUNDLE_IDENTIFIER = {HOST}; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_KEY_UILaunchScreen_Generation = YES;'),
        ("testCfg","testList",f'PRODUCT_BUNDLE_IDENTIFIER = {RUNNER}; GENERATE_INFOPLIST_FILE = YES; TEST_TARGET_NAME = TitleHost; ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES = YES;')
    ]:
        add(key, f'isa = XCBuildConfiguration; buildSettings = {{ PRODUCT_NAME = "$(TARGET_NAME)"; {settings} }}; name = Debug;')
        add(li, f'isa = XCConfigurationList; buildConfigurations = {arr(key)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug;')
    (proj / "project.pbxproj").write_text("// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n" + "\n".join(entries) + "\n}; rootObject = " + ids["project"] + "; }\n")
    def ref(key, name, product):
        return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ids[key]}" BuildableName={quoteattr(product)} BlueprintName={quoteattr(name)} ReferencedContainer="container:TitleProbe.xcodeproj"/>'
    h = ref("host","TitleHost","TitleHost.app")
    t = ref("tests","TitleUITests","TitleUITests.xctest")
    scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
<BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES">{h}</BuildActionEntry>
<BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{t}</BuildActionEntry>
</BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
<Testables><TestableReference skipped="NO" parallelizable="NO">{t}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0"><BuildableProductRunnable runnableDebuggingMode="0">{h}</BuildableProductRunnable></LaunchAction>
</Scheme>'''
    (scheme_dir / "TitleProbe.xcscheme").write_text(scheme)
    return proj


def harvest(archive, tmp, out):
    if not archive.exists(): return False
    p = subprocess.run(["xcrun","xcresulttool","export","attachments","--path",str(archive),"--output-path",str(tmp)], capture_output=True, text=True)
    if p.returncode: return False
    manifest = tmp / "manifest.json"
    if not manifest.exists(): return False
    def walk(obj):
        if isinstance(obj, list):
            for c in obj: yield from walk(c)
        if isinstance(obj, dict):
            if "exportedFileName" in obj: yield obj
            for v in obj.values(): yield from walk(v)
    for a in walk(json.loads(manifest.read_text())):
        src = tmp / a["exportedFileName"]
        label = a.get("suggestedHumanReadableName","") + " " + a.get("name","") + " " + src.name
        if not src.is_file(): continue
        if "title-outcome" in label:
            (out/"result.json").write_text(json.dumps(json.loads(src.read_text()), indent=2)+"\n")
        for prefix, filename in [("01-before-play","01-before-play.png"),("01-initial","01-before-play.png"),("02-outcome","02-outcome.png")]:
            if prefix in label: shutil.copyfile(src,out/filename)
    return (out/"result.json").is_file()


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--device", required=True, help="Booted simulator UDID")
    cli.add_argument("--version", choices=("1.20.4","26.2"), required=True)
    cli.add_argument("--output", type=Path, required=True)
    cli.add_argument("--bundle-id", default="org.angelauramc.amethyst")
    cli.add_argument("--observe-seconds", type=int, default=150)
    args=cli.parse_args()
    out=args.output.resolve(); out.mkdir(parents=True,exist_ok=True)
    if any((out/n).exists() for n in ("TitleProbe.xcresult","result.json","01-before-play.png","02-outcome.png")):
        cli.error("Use a new evidence directory for each attempt")
    archive=out/"TitleProbe.xcresult"
    def capture(name):
        subprocess.run(["xcrun","simctl","io",args.device,"screenshot",str(out/name)],capture_output=True)
    with tempfile.TemporaryDirectory(prefix="amethyst-title-ui-") as t:
        root=Path(t); proj=project(root,args.bundle_id,args.version,args.observe_seconds)
        capture("00-before-automation.png")
        cmd=["xcodebuild","test","-project",str(proj),"-scheme","TitleProbe","-configuration","Debug","-destination","platform=iOS Simulator,id="+args.device,
            "-derivedDataPath",str(root/"derived"),"-resultBundlePath",str(archive),"-parallel-testing-enabled","NO"]
        with (out/"xcodebuild.log").open("w") as log:
            run=subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT)
        capture("03-after-automation.png")
        ok=harvest(archive,root/"attachments",out)
        if not ok:
            (out/"result.json").write_text(json.dumps({"outcome":"automation_error","version":args.version,"gameTitleVerified":False,"detail":"No structured XCTest result was exported; inspect xcodebuild.log and the xcresult bundle."},indent=2)+"\n")
        result=json.loads((out/"result.json").read_text()); print(json.dumps(result,indent=2))
        return 0 if run.returncode==0 and ok else (run.returncode or 1)

if __name__=="__main__":
    raise SystemExit(main())
