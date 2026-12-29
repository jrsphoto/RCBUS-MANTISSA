# Software

| Folder | Contents |
|---|---|
| `driver/` | `mc68882.z80`, the Z180 assembly driver that everything else uses |
| `mathlib/` | C math libraries for `float` (`mc68882_f32.asm`) and `double` (`mc68882_f64.asm`) |
| `xosera/` | assembly library for the Xosera video card, and a C library on top of it (`xosera.h`, `xosera_c.asm`). The C library is new and not well tested |
| `diagnostics/` | `fpu_diag`, which tests a card |
| `examples/hello/` | a small C program to copy when starting your own |

The [programming guide](../docs/programming.md) explains how to use them.

## Building

Run `build.sh` in the folder you want. The options are listed in a comment at the top of each script, and the output goes in `build/`.

To run the tests, build the [simulator](../simulator/README.md) first. Then, from this folder:

```
diagnostics/build.sh sim
mathlib/build.sh sim
mathlib/build.sh sim64
xosera/build.sh sim
xosera/build.sh csim
```

No script builds `f32_hwbench.z80`, `f32_swbench.z80` or `respscope.z80`. I used those on the real machine to take measurements.
