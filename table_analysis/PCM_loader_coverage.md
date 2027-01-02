# Boss 302 PCM loader coverage

The four VBFs establish the application layout. None supplies a separately
identified loader or a recording of the programming session. The two TracKey
headers are reconstructions, so their agreement with Ford's stock headers is
not independent evidence of Ford's TracKey programming procedure.

## File coverage

All four files declare EXE, CAN_HS, standard frames and PCM address 0x7E0.
Their declared erase regions cover 0x10000–0x17FFFF and 0x180000–0x1FFFFF.
Reading the big-endian address and length of each VBF record gives the
following **file order**. Actual transfer order has not been observed.

| Record | Start | Bytes | Contents |
|---|---|---|---|
| 1 | 0x10008 | 0x16FFF8 | Application, IDs and padding |
| 2 | 0x180000 | 0x80000 | Calibration and padding |
| 3 | 0x10000 | 8 | Two PowerPC branches |

Neither VBF region covers 0–0xFFFF. In both 2 MiB files under
`table_analysis/analysis/` (image.bin and factory/image.bin) all 65,536
bytes in that interval are FF. This is consistent with padding and says
nothing about the actual contents of that region in a vehicle.

## Entry points and section metadata

| Image | Branch at 0x10000 | Branch at 0x10004 | Branch at 0x10008 | .sblif_si name address | Apparent section start | Apparent length |
|---|---|---|---|---|---|---|
| 2012 ABB | 0x185D0 | 0xBB86C | 0x185D0 | 0x109F18 | 0xF9B30 | 0 |
| 2012 5BB | 0x185D0 | 0xC2110 | 0x185D0 | 0x112D08 | 0x1016F0 | 0 |
| 2013 ZC | 0x185D0 | 0xBBF2C | 0x185D0 | 0x10A9E8 | 0xFA630 | 0 |
| 2013 5BA | 0x185D0 | 0xC1C5C | 0x185D0 | 0x112C18 | 0x101670 | 0 |

The three instructions are relative PowerPC branches. All targets are inside
the application. These branches do not establish a programming entry point.
For each .sblif_si string, the preceding six big-endian words appear to be a
next-record pointer, name pointer, address, length, alignment and flags.
The name pointer matches the string and the address and length interpretation
agrees with neighboring text records. The name alone cannot establish the
presence of a secondary bootloader. Code elsewhere in the application has
not been exhaustively classified.

## What a programmer still needs

Obtain a documented programming interface for the exact hardware revision,
including any separately supplied loader, supported software transitions,
verification and interrupted-write recovery. Validate on a spare module.
Keep hardware compatibility, vehicle configuration and key provisioning
separate from image integrity. An application backup alone cannot establish
that a replacement module is configured for the vehicle.

Ford's [TracKey installation instructions](https://performanceparts.ford.com/download/instructionsheets/FordInstShtM-9603-MBTKA.pdf)
describe separate key and PCM operations. A voucher alone does not establish
whether a particular red key has been provisioned.

## 2013 label cross-check

The [seller photo](https://i.ebayimg.com/images/g/NywAAeSw-VtnzGNi/s-l960.jpg)
(local copy `s-l960.jpg`) shows catchword DZW2 and module DR3A-12A650-ZC.
Both match the 2013 stock Ford VBF header. The label also shows DR3A-12B684-BA
and supplier code 5WY8908. The photo identifies the pictured unit only.

At PCM address 0x10054 the 2013 ZC and 5BA images both contain `DR3AZC *`.
The 2012 ABB and 5BB images both contain `CR3AABB*`. These eight bytes
correlate each rebuild with the stock module number for that year. They
do not independently identify the physical board or establish compatibility.

[MaxxECU](https://www.maxxecu.com/webhelp/can-oem_ford_mustang_2011.html)
also reports 5WY8908 for a 2013 Mustang GT. Do not use that code alone to
identify a Boss 302. The [5WY8 family pinout](https://ecupinouts.com/en/conti-5wy8-ford/)
has not been verified for this exact module.

## Processor candidates

MPC55xx is a working hypothesis. NXP lists 2 MB embedded flash and 64 KB
on-chip static RAM for both the [MPC5554](https://www.nxp.com/products/MPC5554)
and [MPC5565](https://www.nxp.com/products/MPC5565). Neither is uniquely
identified by the image size or the observed PowerPC instructions.

Using the section record interpretation above, the highest nonempty RAM
section found in each image is `.data.fmc_slowram` (length 0x2C4).
Its exclusive end is 0x4000E5A4 for both stock images, 0x4000E784 for 5BB
and 0x4000E754 for 5BA. These sections fit within a 64 KiB window starting
at 0x40000000. This does not measure physical SRAM capacity or include
all possible runtime allocations. Confirm the chip marking or a board-specific
parts list before making processor-specific assumptions.

**Leading candidate for the pictured 2013 unit — MPC5554.** The
[Trasdata guide](https://www.scribd.com/document/700506132/continental-5wy8-mpc5554-ford)
and [FGTech driver list, page 5](https://www.fgtechnology.eu/driver_list/DRIVER_LIST_BDM_JTAG.pdf#page=5)
both associate Ford Continental 5WY8 with MPC5554. This is family-level
evidence. The guide describes board access by JTAG. It does not document
the vehicle diagnostic programming protocol.
[AutoTuner](https://us.autotuner.com/blogs/news/ford-group-vehicles-from-2004-2015-with-continental-5wy8-ecu-now-on-the-autotuner-tool)
reports OBD support for selected 5WY8 vehicles, but its Mustang engine
list does not explicitly include the 5.0 Boss 302. Neither source validates
an OBDLink EX write or a complete strategy replacement.

## Cross-model evidence

Use Copperhead 2048K as the research scope. The [Whipple RTD guide](https://latemodel.cachefly.net/downloads/instructions/HPTunerRTDManual.pdf#page=2)
groups 2011–2014 Mustang 5.0L applications under that controller.
A [K-Suite 2.31 release listing](https://ecutechnologies.co.za/2017/06/k-suite-2-31-update/)
reports OBD writing for Continental 5WY8 Mustangs and explicitly lists
2011 and 2013 GT automatics and the 2012 Boss 302. The listing does not
specify whether writes include executable code. Shared tooling support
does not establish tune interchangeability. Check 2010 units individually
since [Garrett Tuning](https://www.garretttuning.com/products/ar3a-12a650-abd-2010-mustang-gt-4-6l-3v-mnb3)
identifies the 2010 GT AR3A-12A650-ABD as Spanish Oak.
