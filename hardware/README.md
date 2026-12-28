# Hardware

> **Don't order boards yet.** I'm partway through merging RN1 and RN2 into one resistor pack. Until that's finished, the layout has shorts and missing connections.

| | |
|---|---|
| `kicad/` | KiCad 10 project. Open `rcbus-fpu.kicad_pro` |
| `schematic.pdf` | the current schematic, including the unfinished resistor change |
| `gal/` | GAL source (`rcbusfpu.pld`), the file to burn (`rcbusfpu.jed`) and a timing check |
| `fabrication/` | Gerbers, parts list and part positions |

## Fabrication files

The files in `fabrication/` were exported on 2026-12-12 and match the first working board. The layout in `kicad/` has changed since. The Gerbers still have RN1 and RN2 as separate 5-pin packs, and they don't include a later rerouting of the bus clock and D1 traces. I'll export a new set when the layout is fixed.

The pin tables in [glue-logic.md](../docs/glue-logic.md) also describe the first board.

Use the parts list for R1, which is 20 ohms. The schematic still says 33.

## Board details

The board is 101.65 x 53.39 mm with four layers. The top, bottom and first inner layer have ground fills, and the second inner layer is +5V. All the parts are through-hole.

## Rebuilding the GAL file

```
cd gal
galette rcbusfpu.pld
python3 timing-sim.py
```

`timing-sim.py` also tests the old faulty equations and the slow -15 part, so you'll see some failures. Look for `ATF22V10C-7` and `-10` under "the corrected source". Both should end in `ok`.

## License

Copyright (c) 2026 John Scherer. This folder is licensed under the CERN Open Hardware Licence Version 2, Permissive (CERN-OHL-P v2); see [LICENSE](LICENSE). It is provided without warranty of any kind, including satisfactory quality and fitness for a particular purpose.

Source location: https://github.com/jrsphoto/RCBUS-MANTISSA

The MC68882 socket footprint is copied from the KiCad libraries, which are under CC-BY-SA 4.0 with an exception for use in designs.
