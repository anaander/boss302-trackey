# Copperhead CLI

Run from the repository root. Tested on Python 3.11. Offline commands use
the standard library. The CLI emits JSON. Errors return a nonzero status.
A successful command means that the requested analysis completed. No
command programs a module or authorizes programming.

## Offline workflow

```sh
stock=stock/DR3A-14C204-ZC.VBF
target=trackey/DR3A-SEMABM-5BA.VBF
python3 -m copperhead inspect "$target"
python3 -m copperhead verify "$target"
python3 -m copperhead compare "$stock" "$target"
python3 -m copperhead preflight "$target" --current "$stock"
python3 -m copperhead simulate "$target" --current "$stock"
python3 -m unittest discover -v
```

- `inspect` parses the repository's VBF 2.3 EXE layout, checks block addresses,
  sizes, CRCs, container sum and calibration ID, and emits a manifest. For raw
  backups it accepts 0x1F0000 bytes or a 2 MiB image with a 64 KiB prefix.
  The image digest and comparisons exclude that prefix. The file digest covers it.
- `verify` also checks the PCM sum and the TracKey hash where applicable.
  These checks cannot establish origin or vehicle suitability.
- `compare` verifies both inputs and reports changed byte counts and first
  differences using PCM addresses. Differences are a normal result.
- `preflight` reports whether the files match known reference digests, year
  and embedded module tag. Inspect the report even on success. Unknown or
  mismatched pairs are explicitly reported. The four reference digests are
  in `offline.py`. They identify the files in this repo only.
- `simulate` accepts the four known images. It copies application and
  calibration bytes into temporary memory and verifies the final digest.
  Omit `--current` to start with empty memory. Supply `--fault interrupt`
  or `--fault corrupt` to test failure handling. Both should exit nonzero.
  Discarding staged data leaves the input unchanged. This exercise models
  no CAN traffic, flash timing, electrical failure or physical recovery.

## Read-only vehicle identification

Install pyserial in a virtual environment. Close other diagnostic applications.
With the vehicle parked, ignition on and engine off, list ports and select
the OBDLink EX explicitly. Replace COM4 with your reported device name.

```sh
python3 -m pip install pyserial
python3 -m copperhead adapters
python3 -m copperhead identify --port COM4 --check-vin
python3 -m copperhead --log session.jsonl preflight trackey/DR3A-SEMABM-5BA.VBF --port COM4 --check-vin
```

The adapter baud rate defaults to 115200. `identify` can auto-select a single
port whose description contains OBDLink. Preflight always stays offline
unless given a port. Adapter settings are reset for the session. The tool
reads STN firmware identification, samples adapter voltage before and after
the vehicle queries, and requests PCM VIN, calibration IDs and CVNs through
OBD Mode 09. Serial parsing was validated against a live OBDLink EX
(STN2232 v5.9.5) on a 2013 Boss 302 on 2027-01-02; the test fixtures remain
synthetic. See `copperhead/AGENTS.md` for the measured hardware session.

Use `--check-vin` to enter the VIN from the car's label at the hidden prompt.
The US VIN check digit is validated even when the optional prompt is omitted.
Live preflight also compares the tenth character with the target reference
year code. See [49 CFR 565.15](https://www.law.cornell.edu/cfr/text/49/565.15)
and the [ELM327 multiline response example](https://www.manualslib.com/manual/3455132/Elm-Elm327.html?page=42).
A blank or invalid PCM VIN stops identification. A replacement PCM can
report a donor VIN. A matching PCM VIN cannot confirm IPC alignment,
key provisioning, physical hardware, or that the firmware is byte-identical.
No IPC query or VIN write is implemented.

Optional `--log PATH` precedes the command and creates a new JSON Lines file.
The VIN reply is redacted. The report includes the last four VIN characters,
year code and calibration identifiers. Keep logs private.
