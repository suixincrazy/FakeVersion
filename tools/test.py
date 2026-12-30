"""Run Objective-C regression checks against macOS Foundation and mock host classes."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    with tempfile.TemporaryDirectory(prefix="fakeversion-tests-") as directory:
        binary = Path(directory) / "regressions"
        subprocess.run([
            "xcrun", "--sdk", "macosx", "clang", "-fobjc-arc", "-fblocks", "-Wall", "-Wextra",
            "-Werror", "-Wno-unused-parameter", "-DFV_TESTING", "-I", str(ROOT / "src"),
            str(ROOT / "tests/regressions.m"), str(ROOT / "src/FVVersion.m"),
            str(ROOT / "src/FVRuntime.m"), str(ROOT / "src/FVVersionHooks.m"),
            str(ROOT / "src/FVUpdateHooks.m"),
            "-framework", "Foundation", "-lobjc", "-o", str(binary),
        ], check=True)
        subprocess.run([str(binary)], check=True)


if __name__ == "__main__":
    main()
