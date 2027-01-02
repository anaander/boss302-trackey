# Copperhead agent handoff

Updated 2027-01-01 · [Repository](https://github.com/anaander/boss302-trackey) · branch `main`
Verified code baseline `88eb33e67903346e53877658fdc85f72c15caecb`

**Start here.** The Python CLI verifies firmware and simulates copies in memory. Its vehicle interface is read-only and has only been tested with mock serial responses. The next milestone is a verified OBDLink EX identification session on the owner's working 2013 Boss 302. No live flasher, IPC query, key provisioning or recovery backend exists.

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

At handoff all 18 tests passed. Both runs verified 2,031,616 bytes in memory. Expected SHA-256 values cover the application and calibration at PCM addresses `0x10000–0x1FFFFF`, excluding the VBF header and any raw prefix.

| Target | Expected image SHA-256 |
|---|---|
| 2012 5BB | `0efedb86171d68a9839f0e209f52019772021f0bab57093be9021bc9f32f8588` |
| 2013 5BA | `c9ffce1d302ed055cff7fc4247b30de280e5b609a77f725bc1da130e05c7d2d0` |

A successful same-year stock-to-TracKey run reports `same_strategy=false` and `live_programming=unavailable`. A zero exit from preflight means a report was produced. Read its fields. Offline preflight can report a mismatch and still exit zero. Simulation rejects unknown references or incompatible pairs. The optional `--fault interrupt` and `--fault corrupt` simulations should exit nonzero. Discarding a memory buffer cannot demonstrate physical recovery.

## Next session

1. **With hardware available**, use a parked car with ignition on and engine off. Close competing diagnostic applications. The last port inventory showed no identifiable OBDLink. Use an explicit port selected from the actual list. The following example uses a POSIX shell and keeps logs outside Git.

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
3. **Acceptance criteria** — repeat the read, confirm stable IDs and CVNs, confirm the independent VIN match and expected year code, and inspect log redaction locally. Keep the full VIN and real session logs out of Git. Logs retain the last four characters and calibration IDs. Add synthetic fixtures for observed formatting and error cases to `tests/test_copperhead.py`. Record adapter firmware and test outcomes. Leave IPC status unverified pending independent evidence.
4. **Without hardware**, extend mock coverage for live preflight through the CLI. Test a valid US 2013 VIN, a wrong-year target, a blank donor PCM, an interrupted multiline reply and log redaction on failures. Check that malformed data cannot yield a successful identity report. Keep all 18 baseline tests passing.
5. **Later work** — collect documentation for the exact hardware revision, supported full strategy transitions, vehicle configuration preservation and recovery. Benchmark any future supported programming backend on a spare controller. Do not treat file order, a successful simulation, a voucher or a shared ECU family as sufficient evidence to program a car.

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
- Review the root README's wide-open-throttle fueling warning before considering any vehicle use. Keep analysis exports separate from original firmware.

Update this handoff when the baseline, hardware evidence or next milestone changes. Record what was measured on hardware separately from simulated results.
