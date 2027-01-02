"""US VIN format and check digit per 49 CFR 565.15. No module writes."""
import re

WEIGHTS = (8, 7, 6, 5, 4, 3, 2, 10, 0, 9, 8, 7, 6, 5, 4, 3, 2)
VALUES = dict(zip("0123456789ABCDEFGHJKLMNPRSTUVWXYZ", "012345678912345678123457923456789"))


def validate_vin(vin):
    if not re.fullmatch(r"[A-HJ-NPR-Z0-9]{17}", vin) or len(set(vin)) == 1:
        raise ValueError("Invalid or blank VIN")
    total = sum(int(VALUES[c]) * w for c, w in zip(vin, WEIGHTS))
    if vin[8] != "0123456789X"[total % 11]:
        raise ValueError("VIN check digit mismatch")
    return vin


def identity(rows, expected=None):
    if len(rows) != 1 or not rows[0].isascii():
        raise ValueError("Expected one ASCII VIN from PCM")
    vin = validate_vin(rows[0].decode("ascii"))
    if expected is not None and validate_vin(expected) != vin:
        raise ValueError("PCM VIN differs from expected vehicle VIN")
    return dict(vin_masked="*" * 13 + vin[-4:], vin_year_code=vin[9],
                vin_match="confirmed" if expected else "no independent VIN supplied",
                ipc_alignment="unverified")


def _normalize_id(value):
    # The firmware's embedded calibration part and the PCM's Mode 09 PID 04 IDs use
    # different punctuation/spacing, so compare on alphanumerics only.
    return re.sub(r"[^A-Z0-9]", "", value.upper())


def check_year(report, vehicle):
    code = {2012: "C", 2013: "D"}.get(report["reference_year"])
    if not code:
        raise ValueError("Unknown image reference year")
    if code != vehicle["vin_year_code"]:
        raise ValueError("PCM VIN year code differs from target reference year")
    target = _normalize_id(report["target"])
    reported = [_normalize_id(c) for c in vehicle["calibration_ids"]]
    return dict(report, vehicle=vehicle, year_code_match=True,
                target_id_reported=any(target == c or target in c or c in target
                                       for c in reported))
