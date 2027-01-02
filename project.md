# Factory TracKey binaries for the Boss 302 PCM

Last updated: 2026-12-31 (internal checksum and calibration hash solved)

## Addresses used in this file

All addresses are **real PCM addresses**, the same convention as `table_analysis/`. All paths are relative to this folder (`Boss302 Trackey/`).

| Folder | Contents |
|---|---|
| `trackey/` | TracKey images (VBFs rebuilt from PCM backups) |
| `stock/` | Ford standard production releases (VBF) |
| `tools/` | Verification scripts |
| `table_analysis/` | Table maps and the descriptor index |

- A raw PCM backup image starts at PCM `0x10000`, so a file offset in it is the PCM address minus `0x10000`.
- An address applies to the file named in its row. Different strategies have different layouts.

---

## 1. Goal

Produce 2012 and 2013 TracKey PCM binaries, and VBFs that contain them, that are **byte-identical to what Ford released**. Where that can't be proven, make them as close to original as the evidence allows.

| Target | Strategy | Calibration | Current file |
|---|---|---|---|
| 2012 TracKey | MBTKAC5 | CR3A-SEMABM-5BB | `trackey/CR3A-SEMABM-5BB.VBF` |
| 2013 TracKey | MBTKB54 | DR3A-SEMABM-5BA | `trackey/DR3A-SEMABM-5BA.VBF` |

Ford's standard (non-TracKey) production releases of the same years are the references for every comparison:

| Reference | Strategy | Calibration | File |
|---|---|---|---|
| 2012 standard | FPRD1F5 | CR3A-14C204-ABB | `stock/CR3A-14C204-ABB.VBF` |
| 2013 standard | FPRH1F5 | DR3A-14C204-ZC | `stock/DR3A-14C204-ZC.VBF` |

### What "byte-identical" can mean here

- **Image content** (`0x10000`–`0x1FFFFF`). This is what the PCM holds, and it can be verified.
- **VBF header** (Ford's text header: release dates, "Released By", module part numbers and so on). This can't be reproduced without Ford's original file. The rebuilds therefore keep a header that says they are rebuilds.
- The goal applies to the image. The container only has to be valid VBF that flashes the image unchanged.

---

## 2. Current state

### TracKey source history

The owner confirmed that the 2012 and 2013 TracKey backups originated as HP Tuners files. The rebuild process extracted raw binaries from those files and packaged the binaries in VBF containers. The stock Ford VBFs are separate references.

The round-trip comparisons below cover the extracted bytes at `0x10000`–`0x1FFFFF`. They do not verify the original HP Tuners read coverage, the extraction step, or acceptance by a live PCM. See [loader coverage](table_analysis/PCM_loader_coverage.md) for the limits of the available images.

### 2013 TracKey (5BA)

| Item | Value |
|---|---|
| Source | PCM backup |
| Image SHA-256 (`0x10000`–`0x1FFFFF`) | `c9ffce1d302ed055cff7fc4247b30de280e5b609a77f725bc1da130e05c7d2d0` |
| VBF SHA-256 | `34a7a59ef468c7c1eb5449515fea2fbb92ef95dce418d971cbb15474318fcebc` |
| VBF file CRC32 | `EBF2AD66` |
| Main-array sum | `4409` |
| Internal checksum (`0x102A2`) | `D4C6`, **PASS** |
| Calibration hash (GOST, `0x1113F4`) | **PASS** (with RAM byte `0x55`; see section 4) |
| Calibration end (PCM) | `0x1C4613` |
| Round trip | The VBF reproduces the extracted raw image byte for byte over the stated range |

### 2012 TracKey (5BB)

| Item | Value |
|---|---|
| Source | PCM backup (copyright string 2011) |
| VBF SHA-256 | `4107bc86f51a0144f181c1d7341d34cce793eca78a9c81bdebc3be72faee5f85` |
| VBF file CRC32 | `15EC54AE` |
| Block CRC16s | `E8DE`, `D62E`, `9602` |
| Main-array sum | `AA32` |
| Internal checksum (`0x102A2`) | `56EB`, **PASS** |
| Calibration hash (GOST, `0x1114CC`) | **PASS** |
| Calibration end (PCM) | `0x1C44C4` |
| Round trip | The VBF reproduces the extracted raw image byte for byte over the stated range |

**Verdict so far:** both files pass the PCM's own internal checksum and its 256-bit GOST hash of the calibration. 5BA's hash still has Ford's mask, unlike the known tool's output. 5BB is byte-identical to a backup from a second car, so its unusual values and zero mask are what Ford shipped. Both files carry Ford's own ID strings, and match Ford's standard releases almost table for table. 5BB is **very likely** and 5BA **likely** byte-identical in flash content to Ford's originals; only Ford's own VBFs can prove it (item 1).

What the checksum pass shows:

- **16-bit checksum:** rules out backup errors or corruption anywhere in the covered area. On its own it would not catch deliberate edits made with a tool that recalculates it.
- **GOST hash:** a cryptographic hash of the whole calibration. It proves each calibration is exactly as it was when its hash was last computed.
- **Tuning tools recompute it (item 3a).** A tool-edited 2013 TracKey file passes too: the tool rewrote the hash and the 16-bit checksum after editing, so a pass alone does not prove a file is Ford-original.
- **Tool fingerprint:** that same tool also **cleared the hash mask** (`0x80` → `0x00`), which drops the non-volatile memory byte from the hash.
  - 5BA still has Ford's `0x80` mask, and its hash needs the `0x55` byte. That fits a hash computed by Ford's process, not by that tool.
  - 5BB's mask is `0x00`. Ford's 2012 build may simply not have used the mask, or 5BB's hash may have been rewritten by a tool. See item 3c.

---

## 3. Confidence levels

| Level | Meaning |
|---|---|
| **Verified** | Checked against Ford-produced data, or by an exact structural test |
| **Strong** | Several independent checks agree, but nothing Ford-produced to compare against directly |
| **Unverified** | Not tested yet |
| **Unknown** | No method yet |

---

## 4. Resolved

### Container and image format

| Item | Finding | Confidence |
|---|---|---|
| VBF v2.3 blocks | Each block is `[addr u32][len u32][data][CRC16-CCITT, poly 0x1021, init 0xFFFF]`. `file_checksum` is the CRC32 (zlib) of everything after the header | Verified (reproduces Ford's ZC and ABB) |
| Block layout | `0x10008` (len `0x16FFF8`), `0x180000` (len `0x80000`), then the 8-byte entry vector at `0x10000`, listed last in the file. Live transfer order is unverified. Erase regions `{0x10000, 0x170000}` and `{0x180000, 0x80000}` | Verified (matches ZC and ABB) |
| Main-array checksum | 16-bit byte sum over `0x10000`–`0x1FFFFF`. Ford records it only as a header comment; no copy is stored in the image | Verified (ZC `6C9E`, ABB `B8A1` match their headers) |
| **Internal image checksum** | Header at `0x1029C`: `0x102A0` u16 extra field, `0x102A2` u16 checksum, `0x102A4` three (start, end-inclusive) ranges, `0x102BC` count = 3. Rule: the 16-bit big-endian word sum over the three ranges, including `0x102A0`–`0x102A3`, is `0x0000`. Taken from the PCM's own check routine (ABB `0xBA8AC`, which walks the range table at `0x102A4`) and confirmed on all four files | Verified |
| **TracKey calibration hash** | TracKey (MBTK) images only. A 16-byte descriptor (5BB `0x1104BC`, 5BA `0x1103E4`) holds an IV pointer, range start, range length and a RAM-byte mask. Four 1 KB GOST 28147-89 tables follow (S-boxes = GOST R 34.11-94 test parameter set), then the 32-byte hash at descriptor + `0x1010`. Hash = GOST R 34.11-94 of the calibration (`0x180000` to its end) plus any masked RAM bytes. The starting value is the 32 bytes of code at the IV pointer (5BB `0x1B240`, 5BA `0x6FCD8`) with their 32-bit words in reverse order. The PCM recomputes it in the background (driver at 5BB `0x914F8`) and compares | Verified (reproduced for 5BB and 5BA) |
| 5BA's extra hash byte | 5BA's mask is `0x80`: one RAM byte (`0x400025E7` in 5BA) is hashed after the calibration. Only the value `0x55` gives the stored hash. The code at 5BA `0xBB744` fills that buffer with a queued 128-byte read (channel 2, offset 0) from the PCM's non-volatile memory. So the byte is byte 7 of a block stored in the module itself, not in the flash image. 5BB's code has the same read (`0xBBC04`), but its mask is 0 | Verified |
| Extra field at `0x102A0` | A **calibration identity tag**. The PCM keeps a 512-byte record in non-volatile memory, protected by its own CRC-16 (reflected poly `0x8408`, seed `0x3791`; ABB `0xB4CD4`). It stores copies of `0x102A2` (checksum) at +`0x1F6` and `0x102A0` (extra field) at +`0x1FC`. At start-up (ABB `0xB5314`) it compares them with the flash; if either differs, it treats the module as reflashed and resets the record. Nothing checks the field against the image contents, and it isn't derived from them (CRC-16, CRC-32 and sum variants over the image ranges tested). Ford's standard releases carry a non-zero value (ABB `4CBE`, ZC `0D1A`). Both TracKey releases, and the tool-edited file, carry `0000`. 5BA's code uses the field the same way (`0xBB500`–`0xBB5AC`). The checksum alone still tells calibrations apart | Verified (function) |
| Scalars and 1D curves (item 4) | The calibration areas were aligned word by word: ABB↔5BB and ZC↔5BA. About 93% of Ford's standard calibration words carry over unchanged. About 3,800 of the rest are pointers that moved because TracKey adds about 16,000 words. Every remaining value difference outside the 2D tables, 43 groups (2012) and 38 (2013), is one of these:<br>• **the same TracKey change in both years** (16 groups each, e.g. 0.15→0.25, 12→6, 0→−25, 0→1, the TracKey limit block at ABB `0x183870`);<br>• **the same TracKey values in both years**, where the standard values differ by year (the 0.7/0.85/0.95 low-RPM multipliers; one byte-config block);<br>• **a 5BB value that is also in ZC or 5BA**, i.e. 2012 took a value that Ford's 2013 files also use (19 groups in 2012: the 56.9…53.6 curve, the 75…175 curve and others);<br>• **layout or ID words**: removed pointer references, the 3 build words at `0x1803E0`/`0x180400` and the 8-word ID block at ABB `0x187230`.<br>Only one is unexplained: the 0.85 scalar (item 5). Nothing looks like backup damage | Verified |
| Second 2012 TracKey backup | A second 2012 TracKey PCM backup (MBTKAC5 / CR3A-SEMABM-5BB), from a **different car** (confirmed by the owner), supplied on 2026-12-31, is **byte-identical** to 5BB across the whole image, `0x10000`–`0x1FFFFF`: the same checksum `56EB`, the same GOST hash, and the same zero mask. Two cars with identical flash rule out a one-off edit or backup artefact. The 5BB-only values and the zero mask are what Ford shipped | Verified |
| Tool-edited file | A 2013 TracKey file edited with a tuning tool differs from 5BA in about 2 KB of calibration. Outside the calibration, only three things changed: the 16-bit checksum, the GOST hash, and the hash mask (`0x80` → `0x00`) | Verified |
| Backup completeness | All four images have the same blank-space pattern: one 320-byte `0xFF` gap in the code, similar zero-filled runs, no `0xFF` runs in the calibration, and `0xFF` outside the covered ranges. The first entry branch is identical | Verified (no anomalies) |
| Checksum coverage | Everything from `0x102A0` to the end of the calibration. Only the 212 bytes of entry branches, ID strings and header at `0x10000`–`0x1029F` are outside it. The rest of the image is blank `0xFF` | Verified |
| Builder fidelity | The builder reproduces Ford's ZC binary section byte for byte | Verified |
| Code encoding | Classic PowerPC (Book E), not VLE. `0x10000` holds two entry branch instructions | Verified |
| Data format | Big-endian IEEE float32 calibration data | Verified |
| 2D table descriptors | `[n1 u8][n2 u8][00 00][ax1 ref][ax2 ref][table ptr]`, axis ref → `[count][ptr]` → (breakpoint, index) pairs. The first axis varies fastest | Verified |

### Comparisons with Ford's standard releases

| Check | Result | Confidence |
|---|---|---|
| 5BB is built on ABB | 5BB's ID block at `0x10050` contains "CR3AABB" | Verified |
| 2012 2D tables | 471 of ABB's 475 2D tables are byte-identical, data and axes, in 5BB | Verified |
| 2013 2D tables | 476 of ZC's 477 2D tables are byte-identical, data and axes, in 5BA | Verified |
| Tables only in the TracKey files | 5BA has 680 2D tables. Most of the extra ones are named TracKey tables; only 6 unnamed tables are missing from ZC | Verified |
| 5BB vs 5BA code | 74.4% identical after alignment; about 28 KB genuinely changed. This is expected between two strategy releases | Verified |
| TracKey vs standard code | Different strategies. The code can't be compared directly, so it can't be checked against Ford stock | Verified (limitation) |
| ABB and ZC authenticity | Ford release metadata, all CRCs valid, main sums match their headers | Verified |

### Remaining 2D differences from standard

| Year | Table | Difference | Assessment |
|---|---|---|---|
| 2013 | Fuel Base Open Loop Lost Fuel vs ECT vs Load (ZC `0x1A248C`; 5BA `0x1AC914` / `0x1ACAF4`) | 4–11 of 120 cells. ZC has small values (0.01–0.065) at about 60–90 °F, where 5BA has 0 | The same table differs in 2012 too, so this is probably a deliberate Ford TracKey choice rather than damage |
| 2012 | The same Lost Fuel table (ABB `0x1A23DC`) | 4 cells | As above |
| 2012 | Three VCT cam feed-forward duty-cycle tables, vs phasing rate (−200…200) × oil temperature (30–260 °F): intake bank 1 and intake bank 2 (ABB `0x1AEE74`, `0x1AF014`; 5BB `0x1BD95C`, `0x1BDAFC`; about −0.01 in 12 cells each) and exhaust bank 2 (ABB `0x1AF764`; about −0.002 in 5 cells). Exhaust bank 1 is unchanged. ABB, ZC and 5BA all have Ford's standard values | 5–12 cells each | Unexplained. It's a small, uneven change (one exhaust bank only), more like a solenoid recharacterisation than a tuner edit, but that can't be proved from the image |

---

## 5. Open items

| # | Item | Why it matters | Method | Status |
|---|---|---|---|---|
| 1 | **Get Ford's own TracKey VBFs** (MBTKAC5 / 5BB, MBTKB54 / 5BA) | The only direct proof of byte identity | Ford Performance TracKey install package, dealer IDS/FDRS calibration cache, or a Ford calibration archive | Open |
| 2 | ~~Internal checksum at `0x102A0`~~ | — | Solved 2026-12-31 (section 4). ABB, ZC, 5BB and 5BA all **pass**. `tools/pcm_checksum.py` verifies any image or VBF | **Resolved** |
| 2a | ~~Extra field at `0x102A0`~~ | — | Explained 2026-12-31: a calibration identity tag used to detect reflashing, not an integrity check (section 4). Zero is consistent in both TracKey releases and harmless | **Resolved** |
| 3 | ~~32 bytes at `0x1114CC`~~ | — | Solved 2026-12-31: a GOST R 34.11-94 hash of the calibration (section 4). 5BB and 5BA both **pass**. `tools/pcm_gosthash.py` verifies it | **Resolved** |
| 3a | ~~Do tuning tools recompute the GOST hash?~~ | — | Yes. A tool-edited file passes, with its hash rewritten and its mask cleared (section 4) | **Resolved** |
| 3b | ~~RAM byte in 5BA's hash~~ | — | It's byte 7 of a 128-byte block read from the PCM's non-volatile memory, and it must be `0x55` (section 4). What the block holds is unknown | **Resolved** |
| 3c | **5BB's zero hash mask** | A zero mask is what the known tool leaves behind. If Ford's 2012 build used a non-zero mask, 5BB's hash was rewritten by a tool | A backup from a second car is byte-identical, mask `0x00` included (section 4). The zero mask is Ford's 2012 build | **Resolved** |
| 4 | ~~Scalars and 1D curves vs standard~~ | — | Done 2026-12-31 (section 4). Every non-2D difference is explained except the 0.85 scalar in item 5. List: `table_analysis/Boss302_scalar_curve_differences.csv` | **Resolved** |
| 5 | **Known 5BB-only values** | 5BB has 0.85 at `0x1813E0` where ABB, ZC and 5BA have 0.75. The "0.45 curves" are the intake VCT feed-forward duty tables for both banks (5BB `0x1BD95C`, `0x1BDAFC`), every changed value about 0.01 lower than in ABB, ZC and 5BA. The exhaust bank 2 table is about 0.002 lower (section 4). None of these values occur in any other file | A backup from a second car has exactly the same values (section 4). They are genuine 2012 TracKey values | **Resolved** |
| 6 | ~~Patches in the backups~~ | — | Confirmed by the owner (2026-12-31): no patches were applied to either backup | **Resolved** |
| 7 | ~~Backup completeness~~ | — | No anomalies (section 4) | **Resolved** |
| 8 | **Explain the remaining 2D differences** (section 4) | Every difference from standard should have a TracKey explanation | Check whether the TracKey code reads those tables differently, or ask a Ford or TracKey source | Open (origin settled: the 2012 differences are Ford's, confirmed by a second car; only the reason is unknown) |
| 9 | **VBF header fields** | The rebuilt headers use ZC's and ABB's layout with each file's own part number. Fields Ford would have set (module part number, vehicle calibration, dates) are unknown | Only item 1 can supply these. Until then, keep the "rebuilt, not a Ford release" wording | Accepted limitation |

### Priority

1. Item 1: Ford's own TracKey VBFs, whenever a source appears. It's the only remaining route to proof, and the only source for the VBF header fields (item 9).
2. Item 8: why Ford changed the few remaining tables. This no longer affects byte identity. (Items 2, 2a, 3, 3a, 3b, 3c, 4, 5, 6 and 7 are done.)

---

## 6. Safety

- Container CRCs, the main sum and the internal checksum are all correct. Both TracKey images also pass the GOST calibration hash. The `0x102A0` extra field is only a reflash-detection tag (item 2a). **Flashing a rebuilt VBF is at your own risk** until those are resolved.
- Never flash a file made for analysis, such as a marker-test export.

---

## 7. Supporting files

| File | Contents |
|---|---|
| `tools/test_vbf_layout.py` | Compares each rebuild with its same-year Ford reference and verifies block layout, CRCs and sums |
| `tools/pcm_checksum.py` | Verifies the internal checksum of a PCM image or VBF, and prints the value that would make it pass |
| `tools/pcm_gosthash.py` | Verifies the TracKey GOST calibration hash of a PCM image or VBF |
| `table_analysis/Boss302_descriptor_index.csv` | All 680 2D tables in 5BA: axes, table name where matched, whether identical in ZC |
| `table_analysis/Boss302_scalar_curve_differences.csv` | Every value difference outside the 2D tables, standard vs TracKey for each year, with its classification |
| `table_analysis/Boss302_table_map.csv` | 5BA: named tables mapped to addresses |
| `table_analysis/Boss302_factory_table_map.csv` | ZC: named tables mapped to addresses. **The three Lost Fuel 8x15 placements (IDs 32740, 21323, 32741) are wrong**: they sit on 15x12 startup tables |
| `table_analysis/Boss302_PCM_mapping.md` | Write-up of the table mapping, image layout and checksum |
