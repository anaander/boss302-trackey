import contextlib
import io
import unittest
from unittest.mock import Mock

if __package__:
    from . import boss2013 as boss
else:
    import boss2013 as boss


class Tests(unittest.TestCase):
    def test_adapter(self):
        port = Mock()
        port.read_until.side_effect = [b"ATD\rOK\r>"] + [b"OK\r>"] * 7 + [
            b"013\r0: 49 04 01 44 52 33\r1: 41 2D 53 45 4D 41 42\r2: 4D 2D 35 42 41 00\r>",
            b"49 06 01 AB CD 01 23\r>"]
        with contextlib.redirect_stdout(io.StringIO()) as out:
            boss.identify(port)
        self.assertIn("DR3A-SEMABM-5BA", out.getvalue())
        self.assertIn("ABCD0123", out.getvalue())
        self.assertEqual([c.args[0] for c in port.write.call_args_list
                          if not c.args[0].startswith(b"AT")], [b"0904\r", b"0906\r"])

    def test_bad_responses(self):
        for rows in (["013", "0: 490401", "2: 00"], ["490401"], ["7F0911"], ["NO DATA"]):
            with self.assertRaises(ValueError):
                boss.decode_report(rows, 4, 16)
        port = Mock()
        port.read_until.return_value = b"OK\r"
        with self.assertRaises(ValueError):
            boss.identify(port)

    def test_backup(self):
        ref = boss.reference()
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertTrue(boss.compare(ref, ref))
            self.assertTrue(boss.compare(ref, bytes(boss.BASE) + ref))
            self.assertFalse(boss.compare(ref, ref[:-1] + bytes([ref[-1] ^ 1])))
            with self.assertRaises(ValueError):
                boss.compare(ref, ref[1:])
