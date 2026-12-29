"""Pack FakeVersion into a rootless Debian archive using the Python standard library."""
import argparse
import gzip
import io
from pathlib import Path
import tarfile

ROOT = Path(__file__).resolve().parents[1]
INSTALL_DIR = "var/jb/Library/MobileSubstrate/DynamicLibraries"


def control_fields(data):
    return dict(line.split(": ", 1) for line in data.decode("utf-8").splitlines() if line)


def tar_gz(files):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.USTAR_FORMAT) as tar:
        directories = set()
        for p in files:
            parts = p.split("/")[:-1]
            directories.update("/".join(parts[:n]) for n in range(1, len(parts) + 1))
        for path in sorted(directories):
            entry = tarfile.TarInfo(f"./{path}/")
            entry.type = tarfile.DIRTYPE
            entry.mode = 0o755
            tar.addfile(entry)
        for path, (data, mode) in files.items():
            entry = tarfile.TarInfo(f"./{path}")
            entry.size = len(data)
            entry.mode = mode
            tar.addfile(entry, io.BytesIO(data))
    return gzip.compress(buf.getvalue(), mtime=0)


def ar_member(name, data):
    header = f"{name + '/':16}{0:<12}{0:<6}{0:<6}{'100644':8}{len(data):<10}\x60\n"
    return header.encode("ascii") + data + (b"\n" if len(data) % 2 else b"")


def build(dylib, output_dir):
    control = (ROOT / "resources/control").read_bytes()
    metadata = control_fields(control)
    library = dylib.read_bytes()
    plist = (ROOT / "resources/FakeVersion.plist").read_bytes()
    control += f"Installed-Size: {(len(library) + len(plist) + 1023) // 1024}\n".encode()
    payload = {
        f"{INSTALL_DIR}/FakeVersion.dylib": (library, 0o755),
        f"{INSTALL_DIR}/FakeVersion.plist": (plist, 0o644),
    }
    members = [("debian-binary", b"2.0\n"), ("control.tar.gz", tar_gz({"control": (control, 0o644)})),
               ("data.tar.gz", tar_gz(payload))]
    output_dir.mkdir(parents=True, exist_ok=True)
    target = output_dir / f"fakeversion_{metadata['Version']}_{metadata['Architecture']}.deb"
    target.write_bytes(b"!<arch>\n" + b"".join(ar_member(name, data) for name, data in members))
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dylib", type=Path, default=ROOT / "build/FakeVersion.dylib")
    parser.add_argument("--out-dir", type=Path, default=ROOT / "dist")
    args = parser.parse_args()
    print(build(args.dylib, args.out_dir))


if __name__ == "__main__":
    main()
