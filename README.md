# Boss 302 factory TracKey PCM images

This project rebuilds the 2012 and 2013 Mustang Boss 302 TracKey PCM images so that they are as close as possible to Ford's originals, ideally byte-identical. Ford's standard production releases serve as the reference.

Status, findings and open items are in [project.md](project.md).

> [!WARNING]
> **Both TracKey images (2012 5BB and 2013 5BA) run very lean at wide-open throttle in TracKey mode.**
>
> - The TracKey WOT lambda table holds 0.86 (about 12.6:1 AFR on gasoline) at every RPM and coolant temperature. Both images have the same table.
> - Left unchanged, or with fuel of doubtful quality, this risks detonation and engine damage.
>
> **The Normal-key (standard) WOT lambda changed between the two years.** 2012 holds 0.85 (about 12.4:1) until 5,500 RPM; 2013 starts enriching at 5,000:
>
> | RPM | up to 4,500 | 5,000 | 5,500 | 6,000 | 6,250+ |
> |---|---|---|---|---|---|
> | 2012 (5BB) | 0.85 | 0.85 | 0.85 | 0.83 | 0.82 |
> | 2013 (5BA) | 0.85 | 0.835 | 0.83 | 0.82 | 0.82 |
>
> Review and enrich the WOT fuelling before using either image on track, and use only fuel of known quality and octane.

## Copperhead framework

See the [Copperhead CLI guide](copperhead/README.md) for offline verification,
comparison, in-memory simulation and read-only OBDLink EX identification
with VIN checks. Live programming is unavailable.

## Files

| Path | Contents |
|---|---|
| `trackey/CR3A-SEMABM-5BB.VBF` | 2012 TracKey (strategy MBTKAC5), rebuilt from a PCM backup |
| `trackey/DR3A-SEMABM-5BA.VBF` | 2013 TracKey (strategy MBTKB54), rebuilt from a PCM backup |
| `stock/CR3A-14C204-ABB.VBF` | 2012 standard Ford production release (FPRD1F5) |
| `stock/DR3A-14C204-ZC.VBF` | 2013 standard Ford production release (FPRH1F5) |
| `tools/pcm_checksum.py` | Verifies the PCM's internal checksum |
| `table_analysis/` | Table maps, the descriptor index and a write-up of the image layout |

## Verify

```sh
python3 tools/pcm_checksum.py trackey/*.VBF stock/*.VBF
python3 tools/pcm_gosthash.py trackey/*.VBF
```

- `pcm_checksum.py` should print `PASS` for all four files.
- `pcm_gosthash.py` should print `PASS` for both TracKey images.
- Both scripts also accept a raw PCM backup image (starting at `0x10000`).

## Key facts

- **Addresses** are real PCM addresses. In a raw backup image, the file offset is the address minus `0x10000`.
- **VBF container:** CRC16-CCITT on each block, CRC32 over the file body, and a 16-bit byte-sum "main array checksum" recorded in the header.
- **Internal checksum:**
  - Location: the header at `0x102A0`.
  - Rule: the 16-bit word sum over the three listed ranges must be `0x0000`.
  - Coverage: everything except the 212 bytes of IDs at `0x10000`–`0x1029F`.
- **TracKey calibration hash:** the TracKey code checks a 256-bit GOST R 34.11-94 hash of the whole calibration. The starting value comes from the PCM's own code. Both images pass. Tuning tools can recompute this hash, so a pass shows integrity, not Ford origin.
- **Comparison with Ford's standard releases:**

  | Year | 2D tables identical (data and axes) |
  |---|---|
  | 2013 | 476 of ZC's 477 are identical in 5BA |
  | 2012 | 471 of ABB's 475 are identical in 5BB |

## Status

Both TracKey images pass every check available, including the GOST hash of their calibration. The 2012 image is byte-identical to a backup from a second car. They are **not proven** identical to Ford's releases: that needs Ford's own TracKey VBFs.

The rebuilt VBF headers say they are rebuilds, not Ford releases.

**Do not flash any file made for analysis.** Flashing a rebuilt VBF is at your own risk.

## 2013 Boss 302 with TracKey already activated

Run from the repository root with Python 3. This utility does not program a PCM or keys.

```sh
python3 tools/boss2013.py verify
python3 tools/boss2013.py compare table_analysis/analysis/image.bin
python3 tools/boss2013.py export 5BA-analysis.bin
python3 -m unittest discover -s tools
```

The reference is pinned to the current 2013 VBF by SHA-256. Export creates a new offline
analysis file containing PCM addresses 0x10000 through 0x1FFFFF. It omits the VBF
metadata and programming order. Compare accepts that raw layout or a 2 MiB dump
starting at zero, ignoring the first 64 KiB in the latter. A mismatch returns exit
status 1. The archived example is not a fresh read from your vehicle.

For a read-only identification check, close other diagnostic applications and
connect the OBDLink EX with ignition on and engine off. In a Python virtual environment run

```sh
python3 -m pip install pyserial
python3 -m serial.tools.list_ports
python3 tools/boss2013.py identify COM4
```

Replace COM4 with the adapter port (on macOS use the reported /dev/cu.* path).
The tool resets adapter settings to defaults for the session and requests Mode 09
calibration IDs and verification numbers from the PCM. These identifiers cannot
establish byte identity or confirm key activation. Adapter responses have only
been tested with simulated data. No PCM loader or hardware programming backend is included.
