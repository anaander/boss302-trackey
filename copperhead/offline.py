"""File comparisons and local memory simulation only."""
from hashlib import sha256
from .firmware import BASE, END, require

# SHA-256 over the extracted application + calibration, excluding the first 64 KiB.
REFERENCES = {
    "42eb57232602ef74512917f2816abe53a3ef1ddb94024094b23ee0a29d94817f": 2012,
    "0efedb86171d68a9839f0e209f52019772021f0bab57093be9021bc9f32f8588": 2012,
    "cd24c1bdcf90d4b3f015c3cf7e64388f5f27930a6dcb0a820ac72ea1ce33c0e9": 2013,
    "c9ffce1d302ed055cff7fc4247b30de280e5b609a77f725bc1da130e05c7d2d0": 2013,
}


def preflight(target, current=None):
    dest = target.verify()
    year = REFERENCES.get(dest["image_sha256"])
    report = dict(target=dest["calibration"], reference_year=year,
                  hardware="unverified", vehicle_configuration="unknown",
                  recovery="unverified", live_programming="unavailable")
    if current:
        src = current.verify()
        report.update(current=src["calibration"], same_strategy=src["strategy"] == dest["strategy"])
        match = bool(year and REFERENCES.get(src["image_sha256"]) == year
                     and src["module_tag"] == dest["module_tag"])
        report["reference_pair"] = "same year and tag" if match else "unknown or mismatched"
    return report


def simulate(target, log, current=None, fault=None):
    report = preflight(target, current)
    require(report["reference_year"], "Simulation requires a recognized reference image")
    if current:
        require(report["reference_pair"] == "same year and tag", "Reference mismatch")
    original = current.data[BASE:] if current else bytes(END-BASE)
    staged = bytearray(original)
    log("simulation_started", **report)
    try:
        # Arbitrary local file chunks. No ECU protocol, erase sequence or bus traffic.
        for offset in range(0, len(staged), 65536):
            if offset == 65536 and fault == "interrupt":
                raise InterruptedError("Simulated interruption")
            staged[offset:offset+65536] = target.data[BASE+offset:BASE+offset+65536]
        if fault == "corrupt":
            staged[-1] ^= 1
        digest = sha256(staged).hexdigest()
        require(digest == target.manifest["image_sha256"], "Simulated readback failed")
    except (OSError, ValueError):
        log("staging_discarded", original_sha256=sha256(original).hexdigest())
        raise
    log("simulation_verified", sha256=digest)
    return dict(report, simulation="verified in memory", bytes_compared=len(staged), sha256=digest)
