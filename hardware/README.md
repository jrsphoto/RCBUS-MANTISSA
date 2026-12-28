# Hardware

| | |
|---|---|
| `kicad/` | KiCad 10 project, with 3D models for the two big chips. Open `rcbus-fpu.kicad_pro` |
| `schematic.pdf` | the schematic |
| `gal/` | GAL source (`rcbusfpu.pld`), the file to burn (`rcbusfpu.jed`) and a timing check |
| `fabrication/` | Gerbers, parts list and part positions |

## Fabrication files

The files in `fabrication/` were exported on 2026-12-28 and match the layout in `kicad/`. I checked it against JLCPCB's published limits for 4-layer boards. The only thing outside them is the small OSC and BUS lettering beside JP1, which is 0.7 mm tall and may print a little soft.

I haven't had this layout made yet. The board I built and tested was the one before it, and these are the differences:

- RN1 and RN2 are now one 6-pin pack, RN1
- the spare header (J3) and the prototype area are gone
- JP1 is a 2x2 header without the parking position, so the bus clock is now on pins 3-4
- J2 is just holes, with no header fitted
- the bus clock and D1 traces were rerouted

If you'd rather have the layout that's been tested, its [Gerbers, parts list and positions](https://github.com/jrsphoto/RCBUS-MANTISSA/tree/4b4a879/hardware/fabrication) are in an earlier commit.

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
