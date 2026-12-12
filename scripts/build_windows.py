"""Build a standalone Windows release, optionally profiling an isolated copy."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / ".tools"


def build(project, output):
    bob = Path(os.environ.get("BOB_JAR", TOOLS / "bob.jar")).resolve()
    java = next((TOOLS / "java").glob("jdk-25*/bin/java.exe"), None) or shutil.which("java")
    if not java or not bob.is_file():
        raise SystemExit("Install Java and set BOB_JAR or provide .tools/java and .tools/bob.jar")
    env = os.environ.copy()
    with bob.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()[:12].upper()
    cache = TOOLS / ("bob-cache-" + digest)
    if cache.is_dir():
        env.setdefault("DM_BOB_ROOTFOLDER", str(cache))
    temp = project / "java-tmp"
    temp.mkdir()
    subprocess.run([
        java, f"-Djdk.net.unixdomain.tmpdir={temp}", f"-Djava.io.tmpdir={temp}",
        "-jar", bob, "--platform", "x86_64-win32", "--variant", "release",
        "--archive", "--bundle-output", output, "build", "bundle",
    ], cwd=project, env=env, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--benchmark", action="store_true", help="time update() in a hidden release")
    parser.add_argument("--source", type=Path, default=ROOT, help="Defold project root")
    parser.add_argument("--output", type=Path, default=ROOT / "exports/performance-preview")
    args = parser.parse_args()
    if os.name != "nt":
        parser.error("Windows is required")
    work = ROOT / "build"
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=work) as folder:
        project = Path(folder)
        for name in ("main", "input", "assets"):
            shutil.copytree(args.source / name, project / name)
        shutil.copy2(args.source / "game.project", project)
        output = args.output.resolve()
        if args.benchmark:
            # The annotated executable never goes into the playable bundle.
            output = project / "out"
            with (project / "main/main.gui_script").open("a", encoding="utf8") as script:
                script.write("\n" + (ROOT / "tests/benchmark.lua").read_text(encoding="utf8"))
        build(project, output)
        if not args.benchmark:
            print(output)
            return
        exe, = output.glob("*/*.exe")
        startup = subprocess.STARTUPINFO()
        startup.dwFlags = subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = 0
        subprocess.run([exe], cwd=exe.parent, startupinfo=startup, timeout=150, check=True)
        rows = (exe.parent / "update.csv").read_text().splitlines()
        if len(rows) != 10:
            raise RuntimeError("Incomplete benchmark")
        print("scene,view,frames,median_ms,p95_ms")
        print(*rows, sep="\n")


if __name__ == "__main__":
    main()
