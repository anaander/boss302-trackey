# Copperhead agent handoff

Updated 2027-01-02 · [Repository](https://github.com/anaander/boss302-trackey) · branch `main`
Verified code baseline `cb85452725b019bd333b5eb3b5a37903241b7cff`

**Start here.** The Python CLI verifies firmware and simulates copies in memory. Its read-only vehicle interface has now completed one verified OBDLink EX identification session on the owner's working 2013 Boss 302 (2027-01-02; see "Hardware session" below) and is no longer mock-only. The next milestone is documentation of the exact hardware revision and supported strategy transitions, plus independent IPC/immobilizer evidence. No live flasher, IPC query, key provisioning or recovery backend exists.

This file can travel separately from the checkout. Obtain the repository above to run the code. All paths below are relative to the repository root. At handoff, local `main` and the locally cached `origin/main` both pointed to the baseline. Check the current Git state before starting. This snapshot does not imply any later work was published.

## Owner's goals and constraints

Build a tune-independent Python utility for Ford Copperhead 2048K controllers using an OBDLink EX. The owner has no IDS access. Two eventual use cases drive the work.

1. Help eligible 2012–2013 Boss owners who bought a TracKey voucher but never received the software. Ford's [installation instructions](https://performanceparts.ford.com/download/instructionsheets/FordInstShtM-9603-MBTKA.pdf) describe separate key and PCM operations. Check key status independently.
2. Restore the same strategy to a compatible replacement PCM if the owner's unit fails. The owner's 2013 already has working TracKey and an activated red key. Preserve it as a read-only reference. A spare may contain a donor VIN or no usable VIN.

The owner specifically flagged VIN consistency across the powertrain control module (PCM), instrument panel cluster (IPC) and other modules. A PCM VIN match alone leaves IPC alignment, immobilizer status and configuration unresolved. Keep hardware identity, software identity and vehicle identity separate.

## Reproduce the baseline

Use Python 3.11 from the repository root. Offline commands need only the standard library. Run modules from this checkout because `copperhead/firmware.py` imports existing code under `tools/`.

```sh
git status -sb
git log -1 --oneline
python3 -m unittest discover -v
stock=stock/DR3A-14C204-ZC.VBF
target=trackey/DR3A-SEMABM-5BA.VBF
python3 -m copperhead verify "$target"
python3 -m copperhead compare "$stock" "$target"
python3 -m copperhead preflight "$target" --current "$stock"
python3 -m copperhead simulate "$target" --current "$stock"
python3 -m copperhead simulate trackey/CR3A-SEMABM-5BB.VBF --current stock/CR3A-14C204-ABB.VBF
```

At handoff all 27 tests passed. Both runs verified 2,031,616 bytes in memory. Expected SHA-256 values cover the application and calibration at PCM addresses `0x10000–0x1FFFFF`, excluding the VBF header and any raw prefix.

| Target | Expected image SHA-256 |
|---|---|
| 2012 5BB | `0efedb86171d68a9839f0e209f52019772021f0bab57093be9021bc9f32f8588` |
| 2013 5BA | `c9ffce1d302ed055cff7fc4247b30de280e5b609a77f725bc1da130e05c7d2d0` |

A successful same-year stock-to-TracKey run reports `same_strategy=false` and `live_programming=unavailable`. A zero exit from preflight means a report was produced. Read its fields. Offline preflight can report a mismatch and still exit zero. Simulation rejects unknown references or incompatible pairs. The optional `--fault interrupt` and `--fault corrupt` simulations should exit nonzero. Discarding a memory buffer cannot demonstrate physical recovery.

## Hardware session (2027-01-02) — measured, not simulated

First verified live read on the owner's 2013 Boss 302, parked, ignition on, engine off, via OBDLink EX on macOS (`/dev/cu.usbserial-223230241074`). Measured values:

| Field | Value |
|---|---|
| Adapter firmware | `STN2232 v5.9.5` |
| Battery voltage (before/after) | 12.6 V / 12.6 V, stable |
| Mode 09 VIN | independent label match **confirmed**; masked `…9055`; year code `D` (2013) |
| Mode 09 calibration ID (PID 04) | `MBTKB54.H32` — the MBTK (TracKey) strategy is active |
| Mode 09 CVN (PID 06) | `AE94D558` |
| Repeatability | identical IDs/CVNs across three reads |
| Session log redaction | verified locally; `VIN redacted` marker present, no unmasked 17-char VIN in the file |

Two real-ECU framing behaviors that the mock fixtures never exercised were found and fixed in `copperhead/reports.py`, with synthetic fixtures added from the observed non-VIN frames:

- The adapter reports the true ISO-TP length but prints trailing CAN-frame padding (a declared 0x13/19-byte CALID arrived as 20 bytes). `decode_report` now trusts the length, truncates padding, and errors only on a genuinely short read.
- The PCM emits ISO 14229 "response pending" frames (`7F 09 78`) while busy, which preceded the real CVN reply. `decode_report` now drops them.

A first read attempt failed with `Incomplete OBD response` while the port read `0.0V` / `CAN ERROR`: this was a lost OBD-port connection (reseating the adapter with the key on restored `12.6V` and communication), not a parser fault. Power/voltage is a prerequisite to any read.

**Still unverified after this session:** IPC alignment, immobilizer/key provisioning, exact hardware revision, and vehicle configuration. A confirmed PCM VIN, CALID and CVN do not establish any of these, nor byte-level firmware equality.

## Next session

1. **To repeat the validated read** (procedure now proven on hardware), use a parked car with ignition on and engine off. Close competing diagnostic applications. On the 2027-01-02 session the OBDLink EX enumerated only after it was connected to the Mac over USB; confirm a non-zero `ATRV` voltage before trusting a read. Use an explicit port selected from the actual list. The following example uses a POSIX shell and keeps logs outside Git.

```sh
python3 -m venv "$HOME/.venvs/copperhead"
. "$HOME/.venvs/copperhead/bin/activate"
python3 -m pip install pyserial
python3 -m copperhead adapters
printf 'OBDLink EX serial port: '
read -r port
python3 -m copperhead identify --port "$port" --check-vin
python3 -m copperhead --log "$HOME/copperhead-$(date +%Y%m%d-%H%M%S).jsonl" preflight trackey/DR3A-SEMABM-5BA.VBF --port "$port" --check-vin
```

2. Have the owner enter the VIN from the vehicle label at the private prompt. The tool resets adapter session settings, identifies STN firmware, samples voltage before and after the queries and reads Mode 09 VIN, calibration IDs and calibration verification numbers (CVNs). Default baud is 115200. A missing or invalid VIN, check-digit failure or independent VIN mismatch stops the read. Live preflight checks the model-year code and reports whether the target calibration ID appears. A different reported ID deserves investigation, especially on a stock car. It cannot establish byte equality.
3. **Acceptance criteria** — met for the owner's car on 2027-01-02 (stable IDs/CVNs, confirmed independent VIN match, expected year code `D`, verified log redaction; see "Hardware session"). Repeat on any new unit before trusting it. Keep the full VIN and real session logs out of Git. Logs retain the last four characters and calibration IDs. Add synthetic fixtures for any further observed formatting or error cases to `tests/test_copperhead.py`. Record adapter firmware and test outcomes. Leave IPC status unverified pending independent evidence.
4. **Without hardware**, extend mock coverage for live preflight through the CLI. A valid US 2013 VIN, a wrong-year target, a blank donor PCM, an interrupted multiline reply, trailing-frame padding, response-pending frames, failure-path log redaction and the end-to-end `run()` -> `check_year` wiring (`test_live_preflight_cli_path`) are now covered. Check that malformed data cannot yield a successful identity report. Keep all 27 baseline tests passing.
5. **Later work** — collect documentation for the exact hardware revision, supported full strategy transitions, vehicle configuration preservation and recovery. The backup-first invariant and write-sequence design below gate any of this. Benchmark any future supported programming backend on a spare controller. Do not treat file order, a successful simulation, a voucher or a shared ECU family as sufficient evidence to program a car.

## Where to work

| Repository path | Responsibility |
|---|---|
| `copperhead/__main__.py` | CLI dispatch, JSON results, exclusive-create JSON Lines logs and private VIN prompt |
| `copperhead/firmware.py` | Bounded parser for the observed VBF 2.3 EXE layout, raw normalization, verification and region comparison |
| `tools/pcm_checksum.py`, `tools/pcm_gosthash.py` | Shared existing integrity checks. Preserve legacy invocations |
| `copperhead/diagnostics.py`, `copperhead/reports.py` | Serial adapter and multiline Mode 09 parsing |
| `copperhead/vehicle.py` | US VIN validation, masking, independent comparison and year checks |
| `copperhead/offline.py` | Four reference digests, offline preflight and memory-only simulation |
| `tests/test_copperhead.py`, `tools/test_*.py` | Framework and legacy regression tests |
| `copperhead/README.md`, `project.md`, `table_analysis/PCM_loader_coverage.md` | CLI usage, reconstruction history, hardware evidence and remaining uncertainties |

## Firmware evidence and limits

| Year | Stock file in `stock/` | TracKey file in `trackey/` | Strategies | Shared tag at `0x10054` |
|---|---|---|---|---|
| 2012 | `CR3A-14C204-ABB.VBF` | `CR3A-SEMABM-5BB.VBF` | FPRD1F5 → MBTKAC5 | `CR3AABB*` |
| 2013 | `DR3A-14C204-ZC.VBF` | `DR3A-SEMABM-5BA.VBF` | FPRH1F5 → MBTKB54 | `DR3AZC *` |

- Preserve the original reference files. Stock VBFs came from Ford. The owner reports the TracKey files were rebuilt from raw exports of HP Tuners reads. Original HPT files and extractor are unavailable. Integrity checks cannot prove Ford release identity. A second car corroborated 2012. The archived 2013 raw match is a reconstruction check.
- The 2013 seller photo showed DZW2, DR3A-12A650-ZC, DR3A-12B684-BA and Continental 5WY8908. The photo was of a reference unit. MPC5554 is the leading family-level candidate, unconfirmed on the owner's board. Broaden research to other Copperhead applications while checking physical compatibility per unit.
- The four files omit the first 64 KiB. Both archived raw prefixes contain only FF. No standalone programming loader or validated transport procedure was located. The two TracKey images change executable strategy as well as calibration. No physical write, recovery, key activation or IPC alignment has been demonstrated by this project.
- **Backup-first invariant.** Any write sequence MUST begin by reading the target PCM's full existing image to a file and verifying that file offline before any erase or write, and MUST refuse to start without a saved, verified backup. No full-image read exists yet (Mode 09 reads identifiers only); capturing `0x10000-0x1FFFFF` needs UDS `ReadMemoryByAddress` (0x23), likely behind `0x27` security access, over ISO-TP — an unvalidated transport here. Offline tooling already verifies a raw `0x1F0000`/`0x200000` backup, so a capture is immediately checkable.
- Review the root README's wide-open-throttle fueling warning before considering any vehicle use. Keep analysis exports separate from original firmware.

## Write sequence (design only — not implemented)

No write, erase, security-access or memory-read code exists. This is the intended shape so the backup-first invariant is built in from the start, not bolted on. Each step must pass before the next begins; any failure aborts without having touched flash.

1. **Identify & gate.** Confirm adapter, voltage, independent VIN match and expected year code (today's read-only `preflight` path). Refuse on a donor/blank VIN or year mismatch.
2. **Backup (mandatory step one of writing).** Read the full `0x10000-0x1FFFFF` image via the future UDS `0x23`/`0x27` transport and write it to a timestamped file outside Git. Re-read or CRC-verify the capture against the module before trusting it.
3. **Verify the backup offline.** Run `firmware.load` + `verify()` (PCM checksum, GOST calibration hash where present) on the saved file. A write MUST NOT proceed unless a saved backup exists and verifies. Retain it as the recovery image.
4. **Preconditions on the target image.** Recognized reference, compatible `erase` layout, block addresses/CRCs, main-array sum, and a deliberate, logged decision about the strategy transition and any IPC/immobilizer/config implications. Stable voltage throughout.
5. **Erase / write / read-back.** Only against a spare controller first, never the owner's running car. After writing, read the image back and confirm it byte-matches the intended target.
6. **Recovery path.** If read-back fails, re-flash the step-3 backup and re-verify. Document every outcome; a successful in-memory `simulate` is not evidence any of this works on hardware.

Record what was measured on hardware separately from simulated results.

Update this handoff when the baseline, hardware evidence or next milestone changes.
