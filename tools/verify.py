"""Check the package identity, payload and iOS architectures without installing it."""
import argparse
import io
from pathlib import Path
import plistlib
import struct
import tarfile

from package import INSTALL_DIR, ROOT, control_fields

CPU_ARM64 = 0x0100000C
SUBTYPE = {"arm64": 0, "arm64e": 2}


def require(test, message):
    if not test:
        raise ValueError(message)


def ar_members(archive):
    require(archive.startswith(b"!<arch>\n"), "Invalid ar header")
    members = {}
    offset = 8
    while offset < len(archive):
        header = archive[offset:offset + 60]
        require(header[58:] == b"\x60\n", "Invalid ar member header")
        name = header[:16].decode("ascii").strip().rstrip("/")
        size = int(header[48:58])
        start = offset + 60
        require(name not in members and 0 <= size <= len(archive) - start, f"Invalid member: {name}")
        members[name] = archive[start:start + size]
        offset = start + size + (size % 2)
    return members


def tar_files(data):
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tar:
        files = {}
        for entry in tar:
            if entry.isdir():
                continue
            name = entry.name.removeprefix("./")
            require(entry.isfile() and name not in files, f"Unexpected entry: {name}")
            files[name] = (tar.extractfile(entry).read(), entry.mode)
    return files


def signed_slice(data, require_signature):
    require(data.startswith(b"\xcf\xfa\xed\xfe"), "Expected a 64-bit little-endian Mach-O")
    cpu, subtype, filetype, ncmds, sizecmds = struct.unpack_from("<5I", data, 4)
    require(cpu == CPU_ARM64 and filetype == 6, "Expected an ARM64 dylib")
    require((subtype & 0xff) in SUBTYPE.values(), "Unexpected CPU subtype")
    offset = 32
    end = offset + sizecmds
    min_ios = None
    install_name = None
    signature = False
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, offset)
        require(size >= 8 and offset + size <= min(end, len(data)), "Invalid load command")
        if cmd == 0x32:
            platform, min_ios = struct.unpack_from("<II", data, offset + 8)
            require(platform == 2, "Expected iOS platform")
        elif cmd == 0x25:
            min_ios = struct.unpack_from("<I", data, offset + 8)[0]
        elif cmd == 0x0d:
            name_offset = struct.unpack_from("<I", data, offset + 8)[0]
            install_name = data[offset + name_offset:offset + size].split(b"\0", 1)[0]
        elif cmd == 0x1d:
            location, length = struct.unpack_from("<II", data, offset + 8)
            signature = length > 0 and data[location:location + 4] == b"\xfa\xde\x0c\xc0"
            signature = signature and location + length <= len(data)
        offset += size
    require(offset == end and min_ios == 0x000f0000, "Expected deployment target iOS 15.0")
    require(install_name == b"@rpath/FakeVersion.dylib", "Unexpected install name")
    require(signature or not require_signature, "Missing embedded code signature")
    return subtype & 0xff


def verify_dylib(data, archs, require_signature):
    if data[:4] != b"\xca\xfe\xba\xbe":
        actual = [signed_slice(data, require_signature)]
    else:
        count = struct.unpack_from(">I", data, 4)[0]
        require(count == len(archs), "Unexpected number of slices")
        actual = []
        for index in range(count):
            cpu, subtype, off, size, align = struct.unpack_from(">5I", data, 8 + 20 * index)
            require(cpu == CPU_ARM64 and off % (1 << align) == 0 and off + size <= len(data),
                    "Invalid fat slice")
            inner = signed_slice(data[off:off + size], require_signature)
            require(inner == (subtype & 0xff), "Fat header and slice disagree")
            actual.append(inner)
    require(sorted(actual) == sorted(SUBTYPE[a] for a in archs), f"Unexpected CPU subtypes: {actual}")


def verify(path, archs, require_signature):
    ar = ar_members(path.read_bytes())
    require(set(ar) == {"debian-binary", "control.tar.gz", "data.tar.gz"} and
            ar["debian-binary"] == b"2.0\n", "Invalid Debian container")
    controls = tar_files(ar["control.tar.gz"])
    require(set(controls) == {"control"} and controls["control"][1] == 0o644, "Invalid control archive")
    info = control_fields(controls["control"][0])
    require(all(info.get(k) == v for k, v in control_fields((ROOT / "resources/control").read_bytes()).items()),
            "Invalid package metadata")
    files = tar_files(ar["data.tar.gz"])
    library, plist = (f"{INSTALL_DIR}/FakeVersion.{ext}" for ext in ("dylib", "plist"))
    require(set(files) == {library, plist}, "Unexpected payload")
    require(files[library][1] == 0o755 and files[plist][1] == 0o644, "Invalid payload permissions")
    require(plistlib.loads(files[plist][0]) == {"Filter": {"Bundles": ["com.ss.iphone.ugc.Aweme"]}},
            "Unexpected injection filter")
    verify_dylib(files[library][0], archs, require_signature)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--arch", choices=SUBTYPE, action="append",
                        help="Expected architectures (default: arm64 and arm64e)")
    parser.add_argument("--allow-unsigned", action="store_true")
    args = parser.parse_args()
    try:
        verify(args.archive, args.arch or list(SUBTYPE), not args.allow_unsigned)
    except (KeyError, ValueError, struct.error, tarfile.TarError) as error:
        parser.exit(1, f"Package verification failed: {error}\n")
    print(f"Verified {args.archive.name}: {', '.join(args.arch or SUBTYPE)}")


if __name__ == "__main__":
    main()
