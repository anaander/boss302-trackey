"""Bounded parser for the observed Copperhead EXE layout. All addresses are PCM addresses."""
from dataclasses import dataclass
from hashlib import sha256
from pathlib import Path
import binascii
import re
import struct
import zlib

from tools import pcm_checksum, pcm_gosthash

BASE, CAL, END = 0x10000, 0x180000, 0x200000
BLOCKS = ((BASE + 8, CAL - BASE - 8), (CAL, END - CAL), (BASE, 8))
REGIONS = {"entry": (BASE, BASE+8), "program_and_ids": (BASE+8, CAL), "calibration": (CAL, END)}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def parse_vbf(data):
    match = re.search(rb'file_checksum\s*=\s*0x([\da-fA-F]{8})\s*;\s*}', data[:16384])
    require(match, "Missing VBF checksum or header terminator")
    header = data[:match.end()].decode("ascii")
    body = data[match.end():]
    crc = zlib.crc32(body)
    require(crc == int(match[1], 16), "VBF body CRC32 mismatch")
    clean = re.sub(r'//[^\n]*', '', header)
    fields = {}
    for key, val in re.findall(r'(\w+)\s*=\s*([^;{}]+);', clean):
        require(key not in fields, f"Duplicate {key}")
        fields[key] = val.strip()
    for key, expected in dict(vbf_version="2.3", sw_part_type="EXE", network="CAN_HS",
                              ecu_address="0x7E0", frame_format="CAN_STANDARD").items():
        require(fields.get(key) == expected, f"Unsupported {key}")
    erase = re.findall(r'\berase\s*=\s*([^;]+);', clean)
    require(len(erase) == 1 and re.sub(r'\s+', '', erase[0]).lower() ==
            '{{0x00010000,0x00170000},{0x00180000,0x00080000}}', "Unexpected erase layout")
    image = bytearray(END)
    records = []
    pos = 0
    for start, size in BLOCKS:
        require(pos + size + 10 <= len(body), "Truncated block")
        require(struct.unpack_from(">II", body, pos) == (start, size), "Unexpected VBF block layout")
        payload = body[pos+8:pos+8+size]
        pos += 10 + size
        check = binascii.crc_hqx(payload, 0xffff)
        require(check == int.from_bytes(body[pos-2:pos], "big"), f"CRC16 mismatch at {start:#x}")
        image[start:start+size] = payload
        records.append(dict(start=hex(start), length=size, crc16=f"{check:04X}"))
    require(pos == len(body), "Trailing VBF data")
    sums = re.findall(r'MAIN ARRAY CHECKSUM\s*>([\da-fA-F]{4})\b', header)
    require(len(sums) == 1 and sum(image) & 0xffff == int(sums[0], 16), "Main array sum mismatch")
    return bytes(image), dict(part=fields.get("sw_part_number", "").strip('"'),
                              crc32=f"{crc:08X}", main_sum=sums[0], blocks=records)


@dataclass(frozen=True)
class Firmware:
    data: bytes
    manifest: dict

    def verify(self):
        ranges = struct.unpack_from(">7I", self.data, 0x102A4)
        a, b, c, d, e, f, count = ranges
        require(count == 3 and a == 0x102A0 <= b < c <= d < CAL == e <= f < END
                and c == b+1 and c % 2 == 0 and d % 2 == f % 2 == 1, "Invalid checksum ranges")
        require(pcm_checksum.check(self.data)[-1], "PCM checksum mismatch")
        result = pcm_gosthash.check(self.data)
        calibration_hash = "absent"
        if result is not None:
            info, ok, _ = result
            # The hashed range lives in the image, so its bounds are always checkable.
            require(info["start"] == CAL and info["end"] == f, "Calibration hash range mismatch")
            # ok is False only on a real mismatch; ok is None means the hash depends on
            # RAM bytes not present in the image (multi-bit mask or long tail) and cannot
            # be confirmed here - that is not evidence of corruption.
            require(ok is not False, "Calibration hash mismatch")
            calibration_hash = "pass" if ok is True else "unverifiable"
        elif self.manifest["strategy"].startswith("MBTK"):
            raise ValueError("Missing TracKey calibration hash")
        return dict(self.manifest, pcm_checksum="pass", calibration_hash=calibration_hash)


def load(path):
    path = Path(path)
    with path.open("rb") as source:
        data = source.read(END + 16385)
    require(len(data) <= END + 16384, "File too large")
    meta = {}
    if path.suffix.lower() == ".vbf" or data.startswith(b"vbf_version"):
        image, meta = parse_vbf(data)
    else:
        require(len(data) in (END, END-BASE), "Expected VBF or 0x1F0000/0x200000 byte raw image")
        image = bytes(BASE) + data[-(END-BASE):]
    strategy = image[0x10043:0x1004a].decode("ascii")
    part = image[0x1008b:0x100a3].split(b'\0')[0].decode("ascii")
    tag = image[0x10054:0x1005c].decode("ascii")
    require(re.fullmatch('[A-Z0-9]{7}', strategy) and re.fullmatch('[A-Z0-9-]+', part)
            and tag.isprintable(), "Malformed image identifiers")
    require(not meta or meta["part"] == part, "Header and embedded calibration IDs differ")
    return Firmware(image, dict(file=str(path), format="VBF" if meta else "raw", strategy=strategy,
                                calibration=part, module_tag=tag, container=meta,
                                file_sha256=sha256(data).hexdigest(),
                                image_sha256=sha256(image[BASE:]).hexdigest()))


def compare(left, right):
    result = {}
    for name, (start, end) in REGIONS.items():
        a, b = left.data[start:end], right.data[start:end]
        first = None
        count = 0
        if a != b:
            for index, (x, y) in enumerate(zip(a, b), start):
                if x != y:
                    if first is None:
                        first = hex(index)
                    count += 1
        result[name] = dict(differences=count, first=first)
    return result
