"""Compare both TracKey containers against the original Ford Boss 302 VBFs."""
import binascii
from pathlib import Path
import re
import struct
import unittest
import zlib

if __package__:
    from . import pcm_checksum
else:
    import pcm_checksum

ROOT = Path(__file__).resolve().parents[1]


class FordLayout(unittest.TestCase):
    def inspect_file(self, name):
        data = (ROOT / name).read_bytes()
        pos = data.index(b"}", data.index(b"file_checksum")) + 1
        header = data[:pos].decode("ascii")
        body = data[pos:]
        fields = dict(re.findall(r"\b(\w+)\s*=\s*([^;{}]+);", header))
        self.assertEqual(fields["sw_part_number"], f'"{Path(name).stem}"')
        self.assertEqual(zlib.crc32(body), int(fields["file_checksum"], 16))
        erase = re.search(r"erase\s*=\s*\{(.*?)\};", header, re.S).group(1)
        regions = tuple(int(v, 16) for v in re.findall(r"0x[0-9a-fA-F]+", erase))
        self.assertEqual(regions, (0x10000, 0x170000, 0x180000, 0x80000))
        image = bytearray(0x200000)
        for start, size in [(0x10008, 0x16fff8), (0x180000, 0x80000), (0x10000, 8)]:
            self.assertEqual(struct.unpack_from(">II", data, pos), (start, size))
            pos += 8
            payload = data[pos:pos + size]
            pos += size
            self.assertEqual(binascii.crc_hqx(payload, 0xffff), struct.unpack_from(">H", data, pos)[0])
            pos += 2
            image[start:start + size] = payload
        self.assertEqual(pos, len(data))
        main_sum = re.search(r"MAIN ARRAY CHECKSUM >([0-9A-F]{4})", header).group(1)
        self.assertEqual(sum(image) & 0xffff, int(main_sum, 16))
        self.assertTrue(pcm_checksum.check(image)[-1])
        return tuple(fields[k].strip() for k in (
            "vbf_version", "sw_part_type", "network", "ecu_address", "frame_format"))

    def test_2012(self):
        self.assertEqual(self.inspect_file("stock/CR3A-14C204-ABB.VBF"),
                         self.inspect_file("trackey/CR3A-SEMABM-5BB.VBF"))

    def test_2013(self):
        self.assertEqual(self.inspect_file("stock/DR3A-14C204-ZC.VBF"),
                         self.inspect_file("trackey/DR3A-SEMABM-5BA.VBF"))
