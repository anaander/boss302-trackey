"""Read-only OBDLink diagnostics. No arbitrary command interface."""
import re
from .vehicle import identity
from .reports import decode_report

# ELM327/STN replies that signal a failed command rather than returnable data.
ADAPTER_ERRORS = ("?", "NO DATA", "STOPPED", "CAN ERROR", "BUS ERROR", "BUS BUSY",
                  "BUS INIT", "UNABLE TO CONNECT", "DATA ERROR", "BUFFER FULL",
                  "FB ERROR", "LV RESET", "ERR")


def adapters():
    from serial.tools.list_ports import comports
    return [dict(port=p.device, description=p.description) for p in comports()]


def identify(port, log, expected=None):
    def query(command):
        log("request", command=command)
        wire = command.encode("ascii") + b"\r"
        if port.write(wire) != len(wire):
            raise OSError("Incomplete serial write")
        raw = port.read_until(b">", size=4096)
        if not raw.endswith(b">"):
            raise OSError(f"Incomplete reply to {command}")
        lines = [s.strip() for s in raw[:-1].decode("ascii").splitlines()]
        lines = [s for s in lines if s and s != command]
        log("response", lines=["VIN redacted"] if command == "0902" else lines)
        if not lines or any(line.startswith(ADAPTER_ERRORS) for line in lines):
            raise ValueError(f"{command} failed")
        return lines

    def single(command):
        lines = query(command)
        if len(lines) != 1:
            raise ValueError(f"Unexpected response to {command}")
        return lines[0]

    def voltage():
        value = single("ATRV")
        if not re.fullmatch(r'\d+(?:\.\d+)?V', value):
            raise ValueError("Invalid voltage response")
        return float(value[:-1])

    version = single("STI")
    if not version.upper().startswith(("STN", "OBDLINK")):
        raise ValueError("Unrecognized STN adapter")
    for cmd in ("ATD", "ATE0", "ATL0", "ATH0", "ATSP6", "ATCAF1", "ATSH7E0", "ATCRA7E8"):
        if single(cmd) != "OK":
            raise ValueError(f"Adapter rejected {cmd}")
    before = voltage()
    vehicle = identity(decode_report(query("0902"), 2, 17), expected)
    ids = [v.rstrip(b'\0 ').decode("ascii") for v in decode_report(query("0904"), 4, 16)]
    if not all(v and v.isprintable() for v in ids):
        raise ValueError("Invalid calibration identifier")
    cvns = [v.hex().upper() for v in decode_report(query("0906"), 6, 4)]
    return dict(**vehicle, adapter=version, voltage_before=before, voltage_after=voltage(),
                calibration_ids=ids, cvns=cvns, hardware="unverified")


def read_vehicle(device, baud, log, expected=None):
    import serial
    if not device:
        matches = [d["port"] for d in adapters() if "obdlink" in (d["description"] or "").lower()]
        if len(matches) != 1:
            raise ValueError("Specify --port explicitly. No unique OBDLink detected.")
        device = matches[0]
    log("connection", port=device, baud=baud)
    with serial.Serial(device, baud, timeout=4, write_timeout=2) as port:
        port.reset_input_buffer()
        return identify(port, log, expected)
