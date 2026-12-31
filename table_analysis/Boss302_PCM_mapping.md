# 2013 Mustang Boss 302 PCM: calibration mapping and layouts

Maps HP Tuners table names and IDs to addresses in two Boss 302 PCM images. Self-contained apart from the companion CSVs, which hold the full table lists.

## 1. Source files

| | Track Key image | Factory image |
|---|---|---|
| VBF | `trackey/DR3A-SEMABM-5BA.VBF` | `stock/DR3A-14C204-ZC.VBF` |
| Strategy | MBTKB54 | FPRH1F5 |
| Origin | Rebuilt from a PCM backup (2026-12-28); header says "not a Ford release" | Ford production release, built 2011-12-20 |
| SHA-256 | `34A7A59EF468C7C1EB5449515FEA2FBB92EF95DCE418D971CBB15474318FCEBC` | `D861FC1891C644CD72567D2A586D437DFF2FEE1BE33ECA0B82BA21134522D397` |
| Has Track Key tables | Yes | No |
| Calibration data | `0x180000` to `0x1C4613` | `0x180000` to `0x1B4F13` |
| Internal checksum (section 8) | `D4C6`, pass | `5F48`, pass |

**Addresses are not interchangeable between the two images.** Check the strategy or part number before using a map.

Paths are relative to `Boss302 Trackey/`.

Table names and IDs come from an editor's definitions, which can be wrong. The factory definition misplaces three Lost Fuel tables (section 9).

## 2. Companion files

| File | Contents |
|---|---|
| `Boss302_descriptor_index.csv` | Track Key image: all 680 2D tables found from their descriptors (section 4a), with axes, name where matched, and whether each is identical in ZC. Added 2026-12-31 |
| `Boss302_table_map.csv` | Track Key image: all 599 tables, 473 with an address |
| `Boss302_factory_table_map.csv` | Factory image: all 391 tables, 317 with an address. **IDs 32740, 21323 and 32741 are misplaced** (section 9) |
| `Boss302_axis_map.csv` | Axis candidates for the 2D tables in both images |
| `Boss302_calibration_differences.csv` | The 5 stock tables first reported as differing between images. Superseded by section 9: only 3 are real differences |
| `Boss302_scalars.csv` | Track Key file: 335 single values and switches. Its candidate addresses are leads only |
| `Boss302_unmapped_regions.csv` | Track Key image: areas with no table assigned. Made before the last few tables and the axes were placed, so slightly out of date |

Table map columns:

- `Confidence`: see section 7
- `Address`: PCM address of the first stored element (hex)
- `HPT_ID`: HP Tuners `[ECM]` ID. Use this as the join key; the same table has the same ID in both files
- `Name`, `Category`: HP Tuners name and navigator path
- `Rows`, `Cols`: data size, excluding axis labels
- `Layout`: see section 4
- `DisplayFactor`: HP Tuners value = stored value x factor
- `NearestAxes` (Track Key map only): superseded by `Boss302_axis_map.csv`
- `TrackKeyFileAddress` (factory map only): the same table's address in the Track Key image, as first mapped. For the current value, join on `HPT_ID`
- `OtherCandidates`: possible addresses for ambiguous tables
- `Basis`: why the address was chosen

## 3. VBF container and address conversion

A text header ends at its closing brace, followed by binary blocks. Each block is:

| Field | Size |
|---|---|
| Address | 4 bytes, big-endian |
| Length | 4 bytes, big-endian |
| Data | `Length` bytes |
| CRC-16 of the data | 2 bytes, big-endian (poly `0x1021`, init `0xFFFF`, not reflected, no final XOR) |

`file_checksum` in the header is standard CRC-32 (zlib) over everything after the header. Both were verified on both files.

Both files hold three blocks: `0x010008` (length `0x16FFF8`), `0x180000` (length `0x80000`), and `0x010000` (length `0x8`).

For calibration addresses (`0x180000` and up):

| Image | Header ends at | File offset of `0x180000` | File offset |
|---|---|---|---|
| Track Key | `0x26A` | `0x170274` | address - `0xFD8C` |
| Factory | `0x399` | `0x1703A3` | address - `0xFC5D` |

## 4. Data layouts

All multi-byte values are **big-endian**. Floats are IEEE-754 32-bit. In the formulas, `A` is the address in the map and indexes start at 0.

| Layout in CSV | Used for | Reading element |
|---|---|---|
| `float32 BE array` | 2D tables and some 1D tables | value[r][c] = float at `A + 4*(r*Cols + c)` |
| `float32 BE (axis,value) pairs` | Most 1D tables | axis[i] = float at `A + 8*i`; value[i] = float at `A + 8*i + 4` |
| `float32 BE (value,axis) pairs` | `LTFT Air Mass vs. Cell` only | value[i] = float at `A + 8*i`; axis[i] = float at `A + 8*i + 4` |
| `uint8 array` | Mapped-point lists, snap-to-line segments, firing order | value[i] = byte at `A + i` |

Rows and columns follow the HP Tuners grid: 2D data is stored row by row. Unused 1D entries are often padded by repeating the last breakpoint.

Example, `Idle RPM Adder vs. ECT` at `0x1A5BA0` in the Track Key image: `20, 350, 50, 300, 80, 250, 110, 150, 140, 50, 160, 0, 220, 0, 240, 0` (°F, rpm).

### Units

- Factor `1`: stored in the units HP Tuners displayed.
- Factor `0.737562`: stored in N·m, displayed in lb-ft.

HP Tuners was set to °F and lb-ft when the values were read.

### 2D axes

Many 2D axes are stored separately as (breakpoint, index) float pairs, and can be shared by several tables:

`600, 0, 1000, 1, 1500, 2, 2000, 3, ...`

- breakpoint[i] = float at `X + 8*i`; index = float at `X + 8*i + 4`
- `IndexOrder` in the axis CSV is `ascending` or `descending` relative to the HP Tuners grid
- Several candidates usually means identical stock and Track Key copies, or several tables with the same breakpoints. These were matched by value only

| Axis | Track Key image | Factory image |
|---|---|---|
| Indicated Engine Torque, RPM | `0x19C4DC` or `0x19C52C` | `0x197254` |
| Indicated Engine Torque, load | `0x19C57C` or `0x19C5CC` | `0x1972A4` |
| Indicated Engine Torque Inverse, torque (N·m) | `0x19C43C` or `0x19C48C` | `0x197204` |

**Spark MBT and Borderline Knock axes** (located from the table descriptors, 2026-12-31). These are sparse normalizers. The editor's 11 or 9 breakpoints are interpolated linearly between the stored (breakpoint, index) points:

| Axis | Track Key image | Factory image | Stored (breakpoint, index) points | Displayed breakpoints |
|---|---|---|---|---|
| MBT RPM | `0x195F5C` (TK set `0x19921C`) | `0x193FE4` | (600,0) (1000,2) (3000,6) (5000,8) (7500,10) | 600, 800, 1000, 1500, 2000, 2500, 3000, 4000, 5000, 6250, 7500 |
| MBT load | `0x195FB4` (TK set `0x199274`) | `0x19403C` | (0.1,0) (0.5,4) (1.1,8) | 0.10, 0.20, 0.30, 0.40, 0.50, 0.65, 0.80, 0.95, 1.10 |
| Borderline RPM | `0x195EBC` (TK set `0x19917C`) | `0x193F44` | (600,0) (750,1) (1000,2) (3000,6) (6000,9) (7500,10) | 600, 750, 1000, 1500, 2000, 2500, 3000, 4000, 5000, 6000, 7500 |
| Borderline load | `0x195F14` (TK set `0x1991D4`) | `0x193F9C` | (0.2,0) (0.35,1) (0.45,3) (0.75,6) (0.9,7) (1.1,8) | 0.20, 0.35, 0.40, 0.45, 0.55, 0.65, 0.75, 0.90, 1.10 |

All four displayed axes match this interpolation exactly.

## 4a. Table descriptors

Each 2D table has a 16-byte descriptor:

| Bytes | Field |
|---|---|
| 0 | Fast-axis point count (n1) |
| 1 | Slow-axis point count (n2) |
| 2–3 | `00 00` |
| 4–7 | Fast-axis reference |
| 8–11 | Slow-axis reference |
| 12–15 | Table data pointer |

- An axis reference points to `[count u8, 00 00 00][pointer]`. The pointer leads to (breakpoint, index) float pairs.
- The table is stored with the fast axis varying fastest. That axis is the editor's column axis.
- The axis point count can be smaller than the table dimension. Examples: the 2-point gear axis (1→0, 5→4) of Fuel Enrichment Delay, and the sparse spark axes above.
- A scan finds 680 descriptors in the Track Key image and 477 in the factory image.
- Every 2D table this map places in the Track Key image starts exactly at a descriptor.

Further tables placed from descriptors (2026-12-31):

| Table | ID | Track Key image | Factory image |
|---|---|---|---|
| Fuel Enrichment Delay vs. RPM vs. Gear | 1524 | `0x1AD7C4` | — |
| Fuel Enrichment Delay vs. RPM vs. Gear - Track Key | 19777 | `0x1AD88C` (stock-first order assumed) | — |
| Closed Loop Lambda at WOT (Flex Fuel) | 33782 | `0x1ADC14` | `0x1A337C` |
| Knock Advance Limit | 44684 | `0x1AF4B0` | `0x1A4914` |
| Fan Speed vs. ECT vs. Ambient Temperature | 44002 | `0x18C3A0` | — |
| Fan Speed vs. ECT vs. Ambient Temperature - Track Key | 18502 | `0x18C430` | — |
| VCT Fuel Economy Max Desired Load vs. RPM vs BP | 38202 | — | `0x1AEA0C` |

## 5. Table families

Address = base + n x spacing. For mapped points, n is 0 to 14.

| Family | Size | Spacing | Track Key image: stock | Track Key image: Track Key | Factory image |
|---|---|---|---|---|---|
| Spark MBT, Mapped Point n | 9x11 | `0x18C` | `0x195FFC` | `0x1992BC` | `0x194084` |
| Spark Borderline Knock, Mapped Point n | 9x11 | `0x18C` | `0x1978BC` | `0x19AB7C` | `0x195944` |
| Indicated Engine Torque, Mapped Point n | 10x10 | `0x190` | `0x19C61C` | `0x19F81C` | `0x1972F4` |
| Indicated Engine Torque Inverse, Mapped Point n | 10x10 | `0x190` | `0x19DF1C` | `0x1A111C` | `0x198BF4` |
| MAP Offset, Mapped Point n | 20x1 | `0x50` | `0x1A2B5C` | `0x1A305C` | `0x19A594` |
| MAP Slope, Mapped Point n | 20x1 | `0x50` | `0x1A355C` | `0x1A3A5C` | `0x19AA94` |
| MAP Quadratic Term, Mapped Point n | 20x1 | `0x50` | `0x1A3F5C` | `0x1A445C` | `0x19AF94` |

In the three MAP families, n = 15 is the "Optimum Power" table.

For the next two families, use n = (cylinder or firing position) - 1:

| Family | Size | Spacing | Track Key image | Factory image |
|---|---|---|---|---|
| Knock Threshold Cyl 1 to 10 | 8x10 | `0x140` | `0x1B0130` | `0x1A5094` |
| Spark Global Adder, 1st to 10th firing cylinder | 16x1 | `0x40` | `0x1935B4` | `0x19276C` |

## 6. Other useful tables

| Table | HPT ID | Size | Layout | Track Key image | Factory image |
|---|---|---|---|---|---|
| Idle RPM Adder vs. ECT | 32955 | 8x1 | axis,value | `0x1A5BA0` | `0x19C1D8` |
| Idle RPM Adder vs. ECT - Track Key | 18504 | 8x1 | axis,value | `0x1A5BE0` | none |
| MAF Airflow vs. Period | 44317 | 40x1 | axis,value | `0x1BF134` | `0x1B0574` |
| MAF Airflow vs. Voltage | 12163 | 30x1 | axis,value | `0x1BF274` | `0x1B06B4` |
| MAF Temp Compensation vs. Airflow vs. IAT | 44318 | 9x10 | array | `0x188944` | `0x188394` |
| Fuel Base Cold vs. ECT vs. Load | 44512 | 8x15 | array | `0x1AA864` (inferred) | `0x1A088C` |
| Closed Loop Lambda at WOT | 33784 | 10x5 | array | `0x1ADA84` | `0x1A32B4` |
| Spark Idle In Gear vs. ECT | 44578 | 5x1 | axis,value | `0x1B27A0` | `0x1A72D4` |
| Knock Retard Limit | 44682 | 8x10 | array | `0x1AF9B0` | `0x1A4CD4` |
| Knock Retard Limit - Track Key | 19781 | 8x10 | array | `0x1AFAF0` (probable) | none |
| Driver Demand Engine Torque | 33008 | 10x10 | array, N·m | ambiguous: `0x1C0D60`, `0x1C1080`, `0x1C1210` | ambiguous: `0x1B20F0`, `0x1B2280`, `0x1B2410` |
| Driver Demand Engine Torque (Track Key) | 18525 | 10x10 | array, N·m | `0x1C0EF0` | none |
| Torque Max IMEP Limit vs. Engine Speed | 44796 | 7x1 | axis,value, N·m | not listed by HP Tuners | `0x1A38BC` (probable) |
| Intake Valve Opening Angle vs. VCT Mapped Points | 38151 | 15x1 | array | `0x194A34` | `0x19346C` |
| Exhaust Valve Closing Angle vs. VCT Mapped Points | 38150 | 15x1 | array | `0x194A70` | `0x1934A8` |
| VCT Fuel Economy Mapped Points | 38223 | 15x1 | uint8 | `0x1BB0B8` | `0x1ADA0C` |
| VCT Emission Reduction Mapped Points | 38222 | 5x1 | uint8 | `0x185474` (probable) | `0x184F5C` (probable) |
| Spark Firing Order vs. Cylinder # | 44602 | 1x12 | uint8 | `0x1BF8E4` | `0x1B0D24` |

Confirmed unless noted.

## 7. Confidence levels

| Level | Meaning | Track Key image | Factory image |
|---|---|---|---|
| Confirmed | Only one location in the calibration area fits every cell | 218 | 271 |
| Probable | One plausible location, but the data has little variety | 18 | 16 |
| Inferred | Values fit; location chosen by table spacing, neighbours or stock/Track Key order | 237 | 30 |
| Ambiguous | A few identical locations; see `OtherCandidates` | 54 | 21 |
| Unresolved | Mostly flat or all-zero tables that fit in many places | 71 | 52 |
| Not found | No match (Master DTC List, not compared as numbers) | 1 | 1 |

Evidence:

- Every cell of every placed table was read back from its VBF and agreed with HP Tuners within display rounding: 25,861 cells (Track Key) and 16,488 cells (factory), no failures.
- 159 tables confirmed separately in both images appear in the same memory order, with no exceptions.
- Control test: of 192 Track Key image tables searched with their values reversed, 3 still matched somewhere. A few wrong matches are possible, mostly among simple tables.

## 8. Known limits

- **Stock and Track Key labels can be swapped where both copies are identical.** They assume stock is stored first. That held for all 14 pairs that could be checked independently, but it is not proven for the identical ones. To settle one, change that table in a copy of the tune, export a binary and see which address changes.
- **Single values are not mapped.** Switches, limits and other scalars have no verified addresses.
- **The editor does not name everything.** 284 of the 680 2D tables in the Track Key image have no name. Only 6 of those are absent from the factory image.
- **Internal PCM checksum: solved (2026-12-31).**
  - Header at `0x1029C`: `[u32 pointer][0x102A0 u16 extra field][0x102A2 u16 checksum][3 x (start, end-inclusive) u32][0x102BC count = 3]`.
  - Rule: the 16-bit big-endian word sum over the three ranges, including both halfwords at `0x102A0`, is `0x0000`. This comes from the PCM's own check routine, which walks the range table at `0x102A4`.
  - Only the 212 bytes at `0x10000`–`0x1029F` (entry branches and ID strings) are outside it.
  - All four reference images pass:

    | Image | Extra field | Checksum |
    |---|---|---|
    | ABB | `4CBE` | `58EA` |
    | ZC | `0D1A` | `5F48` |
    | 5BB | `0000` | `56EB` |
    | 5BA | `0000` | `D4C6` |

  - Verify with `tools/pcm_checksum.py`.
  - The extra field is a calibration identity tag. The PCM stores copies of it and the checksum in a CRC-protected record in non-volatile memory, and resets that record when either changes (a reflash). It isn't checked against the image contents.
- **TracKey calibration hash: solved (2026-12-31).**
  - TracKey images only. A descriptor (Track Key image `0x1103E4`) holds `[IV pointer][range start 0x180000][range length][RAM-byte mask]`. Four 1 KB GOST 28147-89 tables follow, then a 32-byte GOST R 34.11-94 hash at descriptor + `0x1010` (`0x1113F4`).
  - The starting value is the 32 bytes of code at the IV pointer, with their words in reverse order.
  - The Track Key image's mask (`0x80`) adds one RAM byte, which must be `0x55`.
  - Verify with `tools/pcm_gosthash.py`.

## 9. Differences between the two calibrations

**Corrected 2026-12-31.** The factory definition places three 8x15 Lost Fuel tables on the starts of 15x12 startup tables, whose second axis is time 0–120 s:

| ID | Name | Placed at | Should be |
|---|---|---|---|
| 32740 | Lost Fuel vs. ECT vs. Load | `0x1A1EEC` | `0x1A248C` (probable) |
| 21323 | Lost Fuel for Flex Fuel | `0x1A20CC` | `0x1A266C` (identical to the Track Key image's copy) |
| 32741 | Lost Fuel for VCT Retard | `0x1A22AC` | Not determined: only two 15x8 tables exist in this group |

The factory placement of 32743 (Startup Lost Fuel for BP) is also shifted by one table relative to the Track Key definition.

Comparing the images directly by descriptor (data and axes), 476 of the factory image's 477 2D tables are byte-identical in the Track Key image. The real differences are:

- **Fuel Base Open Loop Lost Fuel vs. ECT vs. Load**: factory `0x1A248C` vs Track Key `0x1AC914` / `0x1ACAF4`, 4–11 of 120 cells. The 2012 pair (ABB vs 5BB) differs in the same table.
- **Intake Valve Opening Angle vs. VCT Mapped Points**: 1 value (1D, not re-verified).
- **Exhaust Valve Closing Angle vs. VCT Mapped Points**: 1 value (1D, not re-verified).

The editor also reported two switches that differ, not checked against the binaries:

| Setting | Factory | Track Key |
|---|---|---|
| ETC Pressure/Density Scale | Disabled | Enabled |
| A/C Pressure Switch | Disabled | Enabled |

## 10. Reader example (PowerShell 5.1)

Reads a table by ID and returns values in display units. Run it from `Boss302 Trackey\table_analysis\`; the VBFs are in `..\trackey\` and `..\stock\`.

```powershell
function Read-PcmTable($Vbf, $Map, $Id, $Delta) {
  $raw = [IO.File]::ReadAllBytes((Resolve-Path $Vbf))
  $t = Import-Csv $Map | Where-Object { $_.HPT_ID -eq "$Id" }
  if (-not $t.Address) { throw "Table $Id has no address ($($t.Confidence))" }
  $base = [Convert]::ToInt32($t.Address, 16) - $Delta
  $k = [double]::Parse($t.DisplayFactor, [Globalization.CultureInfo]::InvariantCulture)
  $f32 = { param($o) [BitConverter]::ToSingle([byte[]]($raw[$o+3], $raw[$o+2], $raw[$o+1], $raw[$o]), 0) }
  for ($r = 0; $r -lt [int]$t.Rows; $r++) {
    $row = for ($c = 0; $c -lt [int]$t.Cols; $c++) {
      $i = $r * [int]$t.Cols + $c
      switch -Wildcard ($t.Layout) {
        'uint8*'       { $raw[$base + $i] }
        '*axis,value*' { (& $f32 ($base + 8*$i + 4)) * $k }
        '*value,axis*' { (& $f32 ($base + 8*$i)) * $k }
        '*array'       { if ($t.Layout -like 'float32*') { (& $f32 ($base + 4*$i)) * $k } }
      }
    }
    ($row | ForEach-Object { [Math]::Round($_, 3) }) -join "`t"
  }
}

# Delta: 0xFD8C for the Track Key VBF, 0xFC5D for the factory VBF
Read-PcmTable '..\trackey\DR3A-SEMABM-5BA.VBF' 'Boss302_table_map.csv' 32955 0xFD8C
Read-PcmTable '..\stock\DR3A-14C204-ZC.VBF' 'Boss302_factory_table_map.csv' 44602 0xFC5D
```

Expected: the first call returns 350, 300, 250, 150, 50, 0, 0, 0. The second returns 1, 5, 4, 8, 6, 3, 7, 2, 9, 10, 11, 12.
