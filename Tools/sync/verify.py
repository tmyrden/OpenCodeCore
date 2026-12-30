import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


def hosted_device():
    devices = subprocess.check_output(["xcodebuildmcp", "simulator", "list"], text=True)
    eligible = phone = False
    for line in devices.splitlines():
        runtime = re.search(r"\biOS (\d+)\.", line)
        if runtime:
            eligible = int(runtime[1]) >= 26
        if "(Shutdown)" in line or "(Booted)" in line:
            phone = "iPhone" in line
        match = re.search(r"UDID: ([0-9A-Fa-f-]{36})", line)
        if match and eligible and phone:
            print("Hosted simulator:", match[1], flush=True)
            return match[1]
    raise RuntimeError("no available iPhone on iOS 26+:\n" + devices)


def run(root, scheme, action, configuration):
    workspace = root / scheme / ".swiftpm/xcode/package.xcworkspace"
    workspace.mkdir(parents=True)
    (workspace / "contents.xcworkspacedata").write_text(
        '<Workspace version="1.0"><FileRef location="self:"/></Workspace>'
    )
    dd = root / "DerivedData"
    args = dict(workspacePath=str(workspace), scheme=scheme, configuration=configuration,
                simulatorId=os.environ["SIM_UDID"], derivedDataPath=str(dd),
                preferXcodebuild=True, extraArgs=["-scmProvider", "system",
                "-parallel-testing-enabled", "NO", "CODE_SIGNING_ALLOWED=NO"])
    print(action, scheme, configuration, args["simulatorId"], flush=True)
    result = subprocess.run(["xcodebuildmcp", "simulator", action, "--json", json.dumps(args)],
                            cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print(result.stdout, flush=True)
    result.check_returncode()
    if action == "test":
        if not re.search(r"\b[1-9]\d* (?:tests? passed|passed|completed, 0 failures)", result.stdout, re.I):
            raise RuntimeError("no executed tests reported")
    else:
        binaries = list((dd / "Build/Products/Release-iphonesimulator").glob(
            "**/Independent.framework/Independent"))
        if not binaries:
            raise RuntimeError("missing linked Independent.framework")
        binary = subprocess.check_output(["file", binaries[0]], text=True)
        print(binary)
        if "dynamically linked shared library" not in binary:
            raise RuntimeError("expected a linked Mach-O library")


def verify(package):
    with tempfile.TemporaryDirectory(prefix="shadow-") as temp:
        root = Path(temp)
        shutil.copytree(package, root / "OpenCodeCore")
        run(root, "OpenCodeCore", "test", "Debug")
    with tempfile.TemporaryDirectory(prefix="standalone-") as temp:
        root = Path(temp)
        shutil.copytree(package, root / "OpenCodeCore")
        shutil.copytree(Path(__file__).parent / "consumer", root / "Independent")
        run(root, "Independent", "build", "Release")


def local(udid, package):
    if not re.fullmatch(r"[0-9A-Fa-f-]{36}", udid):
        raise ValueError("expected simulator UUID")
    with (Path(tempfile.gettempdir()) / f"shadow-{udid.upper()}.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        devices = subprocess.check_output(["xcodebuildmcp", "simulator", "list"], text=True)
        if not re.search(r"\(Shutdown\)\s+UDID: " + udid, devices, re.I) or \
                subprocess.run(["pgrep", "-x", "xcodebuild"]).returncode == 0:
            raise RuntimeError("simulator unavailable or Xcode build already active")
        os.environ["SIM_UDID"] = udid
        try:
            verify(package)
        finally:
            # XcodeBuildMCP has no simulator shutdown command.
            devices = subprocess.check_output(["xcodebuildmcp", "simulator", "list"], text=True)
            if re.search(r"\(Booted\)\s+UDID: " + udid, devices, re.I):
                subprocess.run(["xcrun", "simctl", "shutdown", udid], check=True)


if __name__ == "__main__":
    if len(sys.argv) == 3:
        local(sys.argv[2], sys.argv[1])
    else:
        if os.environ.get("GITHUB_ACTIONS") == "true":
            os.environ["SIM_UDID"] = hosted_device()
        verify(sys.argv[1])
    Path(sys.argv[1]).with_name("verified").touch(exist_ok=False)
