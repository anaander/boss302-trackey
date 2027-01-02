"""2013 Boss 302 TracKey 5BA offline verification and read-only OBDLink EX identification."""
import argparse
import hashlib
from pathlib import Path
import sys

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from copperhead.reports import decode_report

from tools import pcm_checksum, pcm_gosthash

VBF = Path(__file__).resolve().parents[1] / "trackey/DR3A-SEMABM-5BA.VBF"
SHA256 = "34a7a59ef468c7c1eb5449515fea2fbb92ef95dce418d971cbb15474318fcebc"
BASE = 0x10000
END = 0x200000


def reference():
    # Pin the entire container, including IDs outside the PCM checksum.
    data = VBF.read_bytes()
    if hashlib.sha256(data).hexdigest() != SHA256:
        raise ValueError("Unexpected 5BA container. Review the file before use.")
    body = data.split(b"\n}", 1)[1]
    image = bytearray(END)
    for address, size in [(0x10008, 0x16fff8), (0x180000, 0x80000), (BASE, 8)]:
        if body[:8] != address.to_bytes(4, "big") + size.to_bytes(4, "big"):
            raise ValueError("Unexpected VBF block layout")
        image[address:address + size] = body[8:8 + size]
        body = body[10 + size:]
    if body or not pcm_checksum.check(image)[-1]:
        raise ValueError("Invalid image or internal checksum")
    result = pcm_gosthash.check(image)
    if not result or result[1] is not True:
        raise ValueError("Calibration hash failed")
    return bytes(image[BASE:])


def compare(expected, raw):
    if len(raw) == END:
        raw = raw[BASE:]
    if len(raw) != END - BASE:
        raise ValueError("Expected a 0x1F0000 or 0x200000 byte raw backup")
    for name, start, stop in [("Entry vector", BASE, BASE + 8),
                              ("Program and IDs", BASE + 8, 0x180000),
                              ("Calibration region", 0x180000, END)]:
        a = expected[start - BASE:stop - BASE]
        b = raw[start - BASE:stop - BASE]
        if a == b:
            print(name, "matches")
        else:
            changes = [i for i, pair in enumerate(zip(a, b)) if pair[0] != pair[1]]
            print(f"{name}: {len(changes)} different bytes, first at PCM 0x{start+changes[0]:06X}")
    return expected == raw


def request(port, command):
    port.write(command.encode("ascii") + b"\r")
    reply = port.read_until(b">", size=4096)
    if not reply.endswith(b">"):
        raise ValueError(f"No complete adapter reply to {command}")
    lines = [line.strip() for line in reply[:-1].decode("ascii").splitlines()]
    return [line for line in lines if line and line != command]


def identify(port):
    for command in ("ATD", "ATE0", "ATL0", "ATH0", "ATSP6", "ATCAF1", "ATSH7E0", "ATCRA7E8"):
        if request(port, command) != ["OK"]:
            raise ValueError(f"Adapter rejected {command}")
    for pid, label, width in [(4, "CALID", 16), (6, "CVN", 4)]:
        rows = request(port, f"09{pid:02X}")
        if rows == ["NO DATA"]:
            raise ValueError(f"No {label} response from PCM")
        for value in decode_report(rows, pid, width):
            print(label, repr(value.rstrip(b"\0 ")) if pid == 4 else value.hex().upper())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(required=True, dest="action")
    actions.add_parser("verify")
    actions.add_parser("compare").add_argument("backup", type=Path)
    actions.add_parser("export").add_argument("output", type=Path)
    reader = actions.add_parser("identify")
    reader.add_argument("port")
    reader.add_argument("--baud", type=int, default=115200)
    args = parser.parse_args()
    if args.action == "identify":
        try:
            import serial
        except ImportError:
            parser.error("Install pyserial with python3 -m pip install pyserial")
        with serial.Serial(args.port, args.baud, timeout=4, write_timeout=2) as port:
            port.reset_input_buffer()
            identify(port)
        return 0
    image = reference()
    print("Verified local MBTKB54 / DR3A-SEMABM-5BA, raw SHA-256", hashlib.sha256(image).hexdigest())
    if args.action == "compare":
        return int(not compare(image, args.backup.read_bytes()))
    if args.action == "export":
        with args.output.open("xb") as output:
            output.write(image)
        if args.output.read_bytes() != image:
            raise OSError("Export verification failed")
        print("Verified offline image at", args.output)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError) as error:
        sys.exit(str(error))
