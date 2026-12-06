"""Record the simulator's actual display and gather launch diagnostics for a clean install."""

import argparse
import json
from pathlib import Path
import plistlib
import signal
import subprocess
import sys
import time


def sim(*args, **kwargs):
    return subprocess.run(["xcrun", "simctl", *map(str, args)], **kwargs)


def record_command(path, args, timeout=90):
    with path.open("w") as output:
        try:
            run = subprocess.run(args, stdout=output, stderr=subprocess.STDOUT, timeout=timeout)
        except subprocess.TimeoutExpired:
            print("Command timed out", file=output)
            return 124
    return run.returncode


def screenshot(device, path):
    sim("io", device, "screenshot", path, check=True)
    subprocess.run(["sips", "-Z", "960", "-s", "format", "jpeg", "-s", "formatOptions", "78",
                    str(path), "--out", str(path.with_suffix(".jpg"))], check=True, stdout=subprocess.DEVNULL)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    app = args.app.resolve()
    info = plistlib.loads((app / "Info.plist").read_bytes())
    bundle = info["CFBundleIdentifier"]
    executable = app / info["CFBundleExecutable"]
    facts = {"version_requested": args.version, "device_model": args.model, "bundle": bundle,
             "title_screen_verified": False}
    (out / "bundle-info.plist").write_bytes(plistlib.dumps(info))
    for filename, command in (
        ("main-build-target.txt", ["xcrun", "vtool", "-show-build", str(executable)]),
        ("linked-libraries.txt", ["otool", "-L", str(executable)]),
        ("package-signature-check.txt", ["codesign", "--verify", "--verbose=4", str(app)]),
    ):
        record_command(out / filename, command)

    models = json.loads(sim("list", "devicetypes", "-j", check=True, capture_output=True).stdout)["devicetypes"]
    model = next(m for m in models if m["name"] == args.model)
    runtimes = json.loads(sim("list", "runtimes", "-j", check=True, capture_output=True).stdout)["runtimes"]
    compatible = [r for r in runtimes if r["isAvailable"] and ".iOS-" in r["identifier"]]
    def rank(runtime):
        major, minor, *_ = map(int, (runtime["version"] + ".0").split("."))
        return abs(major - 26), abs(minor - 5)
    for runtime in sorted(compatible, key=rank):
        new = sim("create", f"Minecraft {args.version}", model["identifier"], runtime["identifier"],
                  text=True, capture_output=True)
        if new.returncode == 0:
            device = new.stdout.strip()
            facts.update(os_version=runtime["version"], os_build=runtime.get("buildversion"))
            break
    else:
        raise RuntimeError("The runner has no compatible simulator for the requested model")
    try:
        sim("boot", device, check=True)
        sim("bootstatus", device, "-b", check=True)
        facts["installed"] = record_command(out / "install.txt", ["xcrun", "simctl", "install", device, str(app)]) == 0
        screenshot(device, out / "01-installed.png")
        recording = subprocess.Popen(["xcrun", "simctl", "io", device, "recordVideo", "--codec=h264",
                                      str(out / "launch.mp4")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            time.sleep(2)
            status = record_command(out / "launch.txt", ["xcrun", "simctl", "launch", device, bundle])
            facts["launch_exit"] = status
            time.sleep(5)
            screenshot(device, out / "02-after-launch.png")
            if status == 0:
                ui = Path(__file__).with_name("run-title-ui.py")
                if ui.is_file():
                    facts["ui_test_exit"] = record_command(out / "ui-runner.txt",
                        [sys.executable, str(ui), "--device", device, "--version", args.version,
                         "--output", str(out / "ui")], timeout=580)
                    result = out / "ui" / "result.json"
                    if result.is_file():
                        facts["ui_result"] = json.loads(result.read_text())
            screenshot(device, out / "03-final.png")
        finally:
            if recording.poll() is None:
                recording.send_signal(signal.SIGINT)
                try:
                    recording.wait(timeout=18)
                except subprocess.TimeoutExpired:
                    recording.terminate()
                    recording.wait(timeout=10)
        record_command(out / "simulator-launch-log.txt",
            ["xcrun", "simctl", "spawn", device, "log", "show", "--last", "15m", "--info",
             "--style", "compact", "--predicate",
             'eventMessage CONTAINS[c] "org.angelauramc.amethyst" OR process == "AngelAuraAmethyst"'])
        crash_dir = Path.home() / "Library/Logs/DiagnosticReports"
        for path in sorted(crash_dir.glob("AngelAuraAmethyst*.ips"))[-2:]:
            (out / path.name).write_bytes(path.read_bytes())
    finally:
        (out / "attempt.json").write_text(json.dumps(facts, indent=2) + "\n")
        print(json.dumps(facts, indent=2))
        sim("shutdown", device)


if __name__ == "__main__":
    main()
