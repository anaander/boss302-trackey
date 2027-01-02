import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import MagicMock, Mock, patch
import zlib

from copperhead import diagnostics, firmware, offline, reports, vehicle

ROOT = Path(__file__).resolve().parents[1]
STOCK = ROOT / "stock/DR3A-14C204-ZC.VBF"
TRACK = ROOT / "trackey/DR3A-SEMABM-5BA.VBF"


class OfflineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.stock = firmware.load(STOCK)
        cls.track = firmware.load(TRACK)

    def test_reference_pairs(self):
        for prefix, year in (("CR", 2012), ("DR", 2013)):
            old, new = [firmware.load(next((ROOT / folder).glob(prefix+"*.VBF")))
                        for folder in ("stock", "trackey")]
            report = offline.simulate(new, Mock(), old)
            self.assertEqual(report["reference_year"], year)
            self.assertEqual(report["bytes_compared"], 0x1f0000)
            self.assertEqual(report["live_programming"], "unavailable")
            self.assertFalse(report["same_strategy"])

    def test_raw(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder) / "sample.bin"
            for offset in (0, firmware.BASE):
                p.write_bytes(self.stock.data[offset:])
                self.assertEqual(firmware.load(p).verify()["image_sha256"], self.stock.manifest["image_sha256"])
            p.write_bytes(self.stock.data[firmware.BASE:-1])
            with self.assertRaises(ValueError):
                firmware.load(p)

    def test_malformed_containers(self):
        data = STOCK.read_bytes()
        with self.assertRaisesRegex(ValueError, "CRC32"):
            firmware.parse_vbf(data[:-1])
        with self.assertRaisesRegex(ValueError, "erase"):
            firmware.parse_vbf(data.replace(b"0x00170000", b"0x00170001"))
        pos = data.index(b"}", data.index(b"file_checksum")) + 1
        for offset, error in ((0, "layout"), (25, "CRC16")):
            body = bytearray(data[pos:])
            body[offset] ^= 1
            header = data[:pos].replace(b"34E6DABE", f"{zlib.crc32(body):08X}".encode())
            with self.assertRaisesRegex(ValueError, error):
                firmware.parse_vbf(header + body)

    def test_raw_corruption(self):
        bad = bytearray(self.stock.data)
        bad[0x180123] ^= 1
        with self.assertRaisesRegex(ValueError, "PCM checksum"):
            firmware.Firmware(bytes(bad), self.stock.manifest).verify()

    def test_gosthash_outcomes(self):
        # The real TracKey image has a single-bit mask and passes.
        info, ok, _ = firmware.pcm_gosthash.check(self.track.data)
        self.assertIs(ok, True)
        self.assertEqual(self.track.verify()["calibration_hash"], "pass")
        with patch.object(firmware.pcm_gosthash, "check", return_value=(info, None, None)):
            # Hash depends on RAM bytes absent from the image: unverifiable, not corrupt.
            self.assertEqual(self.track.verify()["calibration_hash"], "unverifiable")
        with patch.object(firmware.pcm_gosthash, "check", return_value=(info, False, None)):
            with self.assertRaisesRegex(ValueError, "Calibration hash mismatch"):
                self.track.verify()
        # A wrong hashed range is structural and still fails regardless of ok.
        with patch.object(firmware.pcm_gosthash, "check",
                          return_value=(dict(info, end=info["end"] + 2), True, None)):
            with self.assertRaisesRegex(ValueError, "range"):
                self.track.verify()

    def test_row_counter_wraps(self):
        # 29 four-byte IDs -> 119 bytes -> 17 CAN rows; row 16's counter wraps F->0.
        payload = bytes([0x49, 0x04, 29]) + bytes(range(116))
        rows = [payload[o:o + 7] for o in range(0, len(payload), 7)]
        self.assertEqual(len(rows), 17)
        lines = [f"{len(payload):03X}"] + [f"{i & 0xF:X}: " + r.hex(" ") for i, r in enumerate(rows)]
        self.assertTrue(lines[-1].startswith("0:"))
        self.assertEqual(len(reports.decode_report(lines, 4, 4)), 29)

    def test_trailing_frame_padding(self):
        # Observed on hardware: adapter declares 0x13 (19) bytes but prints a padded 20th.
        lines = ["013", "0: 49 04 01 4D 42 54", "1: 4B 42 35 34 2E 48 33", "2: 32 00 00 00 00 00 00"]
        [cal] = reports.decode_report(lines, 4, 16)
        self.assertEqual(cal.rstrip(b"\0"), b"MBTKB54.H32")

    def test_response_pending_frames_skipped(self):
        # Observed on hardware: 7F 09 78 busy frames precede the real single-frame response.
        lines = ["7F 09 78", "7F 09 78", "49 06 01 AE 94 D5 58"]
        [cvn] = reports.decode_report(lines, 6, 4)
        self.assertEqual(cvn.hex().upper(), "AE94D558")

    def test_changes(self):
        report = firmware.compare(self.stock, self.track)
        self.assertGreater(report["calibration"]["differences"], 0)
        self.assertEqual(report["program_and_ids"]["first"], "0x10043")
        self.assertIsNone(firmware.compare(self.track, self.track)["entry"]["first"])

    def test_wrong_year(self):
        other = firmware.load(next((ROOT / "stock").glob("CR*.VBF")))
        with self.assertRaisesRegex(ValueError, "mismatch"):
            offline.simulate(self.stock, Mock(), other)

    def test_faults(self):
        for fault, error in (("interrupt", InterruptedError), ("corrupt", ValueError)):
            log = Mock()
            with self.assertRaises(error):
                offline.simulate(self.stock, log, fault=fault)
            self.assertEqual(log.call_args.args[0], "staging_discarded")

    def test_cli_log(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "session.jsonl"
            cmd = [sys.executable, "-m", "copperhead", "--log", path, "simulate", STOCK]
            first = subprocess.run(cmd, cwd=ROOT, check=True, capture_output=True)
            self.assertEqual(json.loads(first.stdout)["simulation"], "verified in memory")
            data = path.read_text()
            self.assertEqual(json.loads(data.splitlines()[-1])["event"], "result")
            self.assertNotEqual(subprocess.run(cmd, cwd=ROOT, capture_output=True).returncode, 0)
            self.assertEqual(data, path.read_text())


class SerialTests(unittest.TestCase):
    def test_readonly(self):
        port = Mock()
        port.write.side_effect = len
        port.read_until.side_effect = [b"STI\rSTN2230 v1.0\r>"] + [b"OK\r>"] * 8 + [
            b"12.6V\r>", b"014\r0: 49 02 01 31 4D 38\r1: 47 44 4D 39 41 58 4B\r2: 50 30 34 32 37 38 38\r>",
            b"013\r0: 49 04 01 44 52 33\r1: 41 2D 53 45 4D 41 42\r2: 4D 2D 35 42 41 00\r>",
            b"49 06 01 00 AB CD EF\r>", b"12.5V\r>"]
        log = Mock()
        result = diagnostics.identify(port, log, "1M8GDM9AXKP042788")
        self.assertEqual(result["vin_match"], "confirmed")
        self.assertNotIn("31 4D 38", str(log.call_args_list))
        self.assertNotIn("1M8GDM9AXKP042788", str(result))
        self.assertEqual(result["calibration_ids"], ["DR3A-SEMABM-5BA"])
        self.assertEqual(result["cvns"], ["00ABCDEF"])
        self.assertEqual(result["voltage_after"], 12.5)
        self.assertEqual([c.args[0] for c in port.write.call_args_list if c.args[0][:1].isdigit()],
                         [b"0902\r", b"0904\r", b"0906\r"])

    def test_timeout_or_unknown_adapter(self):
        for reply, exc in ((b"STN", OSError), (b"?\r>", ValueError), (b"unknown\r>", ValueError)):
            port = Mock()
            port.write.side_effect = len
            port.read_until.return_value = reply
            with self.assertRaises(exc):
                diagnostics.identify(port, Mock())
            self.assertEqual(port.write.call_count, 1)

    def test_vin_rejection(self):
        for invalid in ("0"*17, "1M8GDM9A0KP042788", "ABC", "I"*17):
            with self.assertRaises(ValueError):
                vehicle.validate_vin(invalid)
        with self.assertRaisesRegex(ValueError, "differs"):
            vehicle.identity([b"1M8GDM9AXKP042788"], "1HGCM82633A004352")

    def test_year_code(self):
        car = dict(vin_year_code="D", calibration_ids=["source"])
        result = vehicle.check_year(dict(reference_year=2013, target="dest"), car)
        self.assertFalse(result["target_id_reported"])  # genuine mismatch
        # Embedded part and Mode 09 cal ID differ only in punctuation: still a match.
        matched = vehicle.check_year(dict(reference_year=2013, target="DR3A-SEMABM-5BA"),
                                     dict(vin_year_code="D", calibration_ids=["DR3ASEMABM5BA"]))
        self.assertTrue(matched["target_id_reported"])
        with self.assertRaises(ValueError):
            vehicle.check_year(dict(reference_year=2012), car)

    def test_adapter_error_reply(self):
        # A non-hex adapter error must surface as "<command> failed", not a hex-parse error.
        port = Mock()
        port.write.side_effect = len
        port.read_until.side_effect = [b"STI\rSTN2230 v1.0\r>"] + [b"OK\r>"] * 8 + [
            b"12.6V\r>", b"UNABLE TO CONNECT\r>"]
        with self.assertRaisesRegex(ValueError, "0902 failed"):
            diagnostics.identify(port, Mock())

    def test_blank_donor_vin_redacted(self):
        # A blank/all-zero donor VIN stops the read, stays redacted, and cannot succeed.
        port = Mock()
        port.write.side_effect = len
        port.read_until.side_effect = [b"STI\rSTN2230 v1.0\r>"] + [b"OK\r>"] * 8 + [
            b"12.6V\r>",
            b"014\r0: 49 02 01 30 30 30 30\r1: 30 30 30 30 30 30 30\r2: 30 30 30 30 30 30\r>"]
        log = Mock()
        with self.assertRaisesRegex(ValueError, "Invalid or blank VIN"):
            diagnostics.identify(port, log)
        self.assertNotIn("30 30", str(log.call_args_list))
        self.assertIn("VIN redacted", str(log.call_args_list))

    def test_interrupted_multiline(self):
        # Length header promises 0x14 bytes but a row is missing mid-reply.
        port = Mock()
        port.write.side_effect = len
        port.read_until.side_effect = [b"STI\rSTN2230 v1.0\r>"] + [b"OK\r>"] * 8 + [
            b"12.6V\r>", b"014\r0: 49 02 01 30 30 30 30\r1: 30 30 30 30 30 30 30\r>"]
        with self.assertRaisesRegex(ValueError, "Incomplete OBD response"):
            diagnostics.identify(port, Mock())

    def test_none_port_description(self):
        with patch.dict(sys.modules, {"serial": Mock()}), patch.object(
                diagnostics, "adapters", return_value=[dict(port="COM1", description=None)]):
            with self.assertRaisesRegex(ValueError, "unique"):
                diagnostics.read_vehicle(None, 115200, Mock())

    def test_ambiguous_port(self):
        with patch.dict(sys.modules, {"serial": Mock()}), patch.object(
                diagnostics, "adapters", return_value=[dict(port="COM1", description="OBDLink")] * 2):
            with self.assertRaisesRegex(ValueError, "unique"):
                diagnostics.read_vehicle(None, 115200, Mock())

    def test_live_preflight_cli_path(self):
        # End-to-end run() -> read_vehicle -> check_year over a mocked serial port,
        # using the real Mode 09 framing observed on hardware (padding + pending frames).
        from copperhead import __main__ as cli
        chars = list("1FA6P8CF0D5100001")  # index 9 (year) = D for 2013
        chars[8] = "0123456789X"[sum(int(vehicle.VALUES[c]) * w
                                     for c, w in zip(chars, vehicle.WEIGHTS)) % 11]
        vin = "".join(chars)
        self.assertEqual(vehicle.validate_vin(vin), vin)
        data = bytes([0x49, 0x02, 0x01]) + vin.encode("ascii")  # 20 bytes
        rows = [data[0:6], data[6:13], data[13:20]]
        vin_reply = ("\r".join([f"{len(data):03X}"] +
                     [f"{i}: " + r.hex(" ") for i, r in enumerate(rows)]) + "\r>").encode("ascii")

        port = Mock()
        port.write.side_effect = len
        port.read_until.side_effect = [b"STN2232 v5.9.5\r>"] + [b"OK\r>"] * 8 + [
            b"12.6V\r>",
            vin_reply,
            b"013\r0: 49 04 01 4D 42 54\r1: 4B 42 35 34 2E 48 33\r2: 32 00 00 00 00 00 00\r>",
            b"7F 09 78\r7F 09 78\r49 06 01 AE 94 D5 58\r>",
            b"12.6V\r>"]
        fake_serial = MagicMock()
        fake_serial.Serial.return_value.__enter__.return_value = port

        args = argparse.Namespace(command="preflight", image=str(TRACK), current=None,
                                  port="COM-TEST", baud=115200, check_vin=True)
        with patch.dict(sys.modules, {"serial": fake_serial}), \
                patch.object(cli, "getpass", lambda *a, **k: vin):
            result = cli.run(args, lambda *a, **k: None)

        self.assertEqual(result["reference_year"], 2013)
        self.assertTrue(result["year_code_match"])
        self.assertEqual(result["vehicle"]["vin_match"], "confirmed")
        self.assertEqual(result["vehicle"]["calibration_ids"], ["MBTKB54.H32"])
        self.assertEqual(result["vehicle"]["cvns"], ["AE94D558"])
        # Different identifier namespaces: a correct car still reports this false.
        self.assertFalse(result["target_id_reported"])
