# Hardware

> **The current PCB layout has an error. Do not order boards yet.** RN1 and RN2 are being merged into one resistor pack and the change is not finished: KiCad's design rule check reports shorts and missing connections around it.

| | |
|---|---|
| `kicad/` | the KiCad 10 project. Open `rcbus-fpu.kicad_pro` |
| `schematic.pdf` | the schematic as it is in `kicad/` now, unfinished change included |
| `gal/` | `rcbusfpu.pld` is the source, `rcbusfpu.jed` the file to burn, `timing-sim.py` the timing check |
| `fabrication/` | Gerbers, parts list and part positions. See the note below |

## The fabrication files

These were exported on 2026-12-12, from the layout the first working board was made from. They are older than the files in `kicad/`:

- they have the two separate 5-pin resistor packs, RN1 and RN2
- they do not have a later rerouting of the bus clock and D1 traces

They will be exported again once the layout is fixed. The pin tables in [../docs/glue-logic.md](../docs/glue-logic.md) describe the first board, with both packs.

The parts list says 20 ohm for R1. The schematic still says 33 ohm. 20 is what is fitted and measured good.

## The board

Four layers, 101.65 x 53.39 mm, ground on the top, bottom and first inner layer, +5V on the second inner layer. All through-hole parts.

## Rebuilding the GAL file

```
cd gal
galette rcbusfpu.pld
python3 timing-sim.py
```

`timing-sim.py` prints failures for the old, faulty equations and for the slow `-15` part on purpose. The lines to read are `ATF22V10C-7` and `-10` under "the corrected source"; each should end in `ok`.

## Licence

Copyright (c) 2026 John Scherer. This folder is licensed under the CERN Open Hardware Licence Version 2, Permissive (CERN-OHL-P v2); see [LICENSE](LICENSE). It is provided without warranty of any kind, including satisfactory quality and fitness for a particular purpose.

Source location: https://github.com/jrsphoto/RCBUS-MANTISSA

The MC68882 socket footprint is a copy from the KiCad libraries, which are under CC-BY-SA 4.0 with an exception for use in designs.
