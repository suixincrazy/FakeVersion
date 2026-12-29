"""Build the FakeVersion iOS dylib with the Xcode iPhoneOS SDK."""
import argparse
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ARCHS = ("arm64", "arm64e")


def run(*args):
    subprocess.run([str(x) for x in args], cwd=ROOT, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--arch", choices=ARCHS, action="append",
                        help="Build one slice; repeat for multiple (default: both)")
    parser.add_argument("--out", type=Path, default=ROOT / "build/FakeVersion.dylib")
    args = parser.parse_args()
    archs = list(dict.fromkeys(args.arch or ARCHS))
    sdk = Path(subprocess.check_output(
        ["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], text=True
    ).strip())
    output = args.out.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="slices-", dir=output.parent) as directory:
        slices = []
        for arch in archs:
            target = Path(directory) / f"FakeVersion-{arch}.dylib"
            run("xcrun", "--sdk", "iphoneos", "clang", "-arch", arch,
                "-isysroot", sdk, "-miphoneos-version-min=15.0",
                "-fobjc-arc", "-fblocks", "-fvisibility=hidden", "-Os",
                "-Wall", "-Wextra", "-Werror", "-Wno-unused-parameter",
                "-DFV_ENABLE_TWEAK=1", "-dynamiclib",
                "-Wl,-install_name,@rpath/FakeVersion.dylib", "-Wl,-dead_strip",
                *sorted((ROOT / "src").glob("*.m")), "-framework", "Foundation", "-lobjc",
                "-o", target)
            run("xcrun", "lipo", target, "-verify_arch", arch)
            slices.append(target)
        artifact = Path(directory) / "FakeVersion.dylib"
        if len(slices) == 1:
            slices[0].rename(artifact)
        else:
            run("xcrun", "lipo", "-create", *slices, "-output", artifact)
        run("xcrun", "lipo", artifact, "-verify_arch", *archs)
        run("codesign", "--force", "--sign", "-", "--timestamp=none", artifact)
        run("codesign", "--verify", "--strict", "--all-architectures", artifact)
        artifact.replace(output)
    print(output)


if __name__ == "__main__":
    main()
