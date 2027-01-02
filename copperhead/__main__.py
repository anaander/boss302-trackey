"""Copperhead offline firmware analysis and read-only vehicle identification."""
import argparse
from datetime import datetime, timezone
import json
from getpass import getpass
from .vehicle import check_year, validate_vin
import sys

from . import diagnostics, firmware, offline


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log", help="create a new timestamped JSON Lines session file")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("adapters", help="list serial ports without opening them")
    identify = sub.add_parser("identify", help="read adapter voltage, CALIDs and CVNs")
    for name in ("inspect", "verify", "compare", "preflight", "simulate"):
        cmd = sub.add_parser(name, help={
            "inspect": "parse file and emit manifest without PCM integrity checks",
            "verify": "verify container (if present) and PCM integrity",
            "compare": "verify and count changed bytes by region",
            "preflight": "report reference matches and unresolved hardware checks",
            "simulate": "test a local copy in memory without connecting to a vehicle",
        }[name])
        cmd.add_argument("image")
        if name == "compare":
            cmd.add_argument("other")
        if name == "preflight":
            preflight = cmd
            cmd.add_argument("--current", help="current firmware file for offline comparison")
        if name == "simulate":
            cmd.add_argument("--current", help="start with this reference instead of blank memory")
            cmd.add_argument("--fault", choices=("interrupt", "corrupt"))
    for cmd in (identify, preflight):
        cmd.add_argument("--check-vin", action="store_true", help="prompt privately for the vehicle VIN")
        cmd.add_argument("--port", help="serial device (preflight stays offline if omitted)")
        cmd.add_argument("--baud", type=int, default=115200)
    args = parser.parse_args()
    if args.command == "preflight" and args.port and args.current:
        parser.error("use --current or --port, not both")
    if args.command == "preflight" and args.check_vin and not args.port:
        parser.error("--check-vin requires a live --port for preflight")
    return args


def run(args, log):
    action = args.command
    if action == "adapters":
        return diagnostics.adapters()
    def read_vehicle():
        expected = None
        if args.check_vin:
            expected = validate_vin(getpass("Expected vehicle VIN: ").strip().upper())
        return diagnostics.read_vehicle(args.port, args.baud, log, expected)

    if action == "identify":
        return read_vehicle()
    target = firmware.load(args.image)
    if action == "inspect":
        return target.manifest
    if action == "verify":
        return target.verify()
    if action == "compare":
        other = firmware.load(args.other)
        return dict(left=target.verify()["calibration"], right=other.verify()["calibration"],
                    regions=firmware.compare(target, other))
    current = firmware.load(args.current) if args.current else None
    if action == "simulate":
        return offline.simulate(target, log, current, args.fault)
    report = offline.preflight(target, current)
    if args.port:
        return check_year(report, read_vehicle())
    return report


def main():
    args = arguments()
    stream = None

    def log(event, **details):
        if stream:
            entry = dict(time=datetime.now(timezone.utc).isoformat(), event=event, **details)
            print(json.dumps(entry), file=stream, flush=True)

    try:
        if args.log:
            stream = open(args.log, "x", encoding="utf-8")
        log("start", command=args.command)
        try:
            result = run(args, log)
        except ImportError as exc:
            raise ValueError("Serial commands require pyserial. Run python3 -m pip install pyserial") from exc
        log("result", result=result)
        print(json.dumps(result, indent=2))
    except (ValueError, OSError) as exc:
        print(json.dumps({"error": str(exc)}), file=sys.stderr)
        if stream:
            try:
                log("error", message=str(exc))
            except OSError:
                pass
        return 1
    finally:
        if stream:
            stream.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
