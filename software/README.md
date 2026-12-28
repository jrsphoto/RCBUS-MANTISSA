# Software

| Folder | What it is |
|---|---|
| `driver/` | `mc68882.z80`, the Z180 assembly driver. Everything else here uses it |
| `mathlib/` | makes C `float` (`mc68882_f32.asm`) or `double` (`mc68882_f64.asm`) use the card |
| `xosera/` | assembly library for the Xosera video card, used by the demos |
| `diagnostics/` | `fpu_diag`, the test that says whether a card works |
| `examples/hello/` | the smallest C program, meant to be copied |

[../docs/programming.md](../docs/programming.md) explains how to use them.

## Building and testing

Each folder with code to build has a `build.sh`; the comment at the top of each lists what it can do. Everything it makes goes in that folder's `build/`.

The tests run in the [simulator](../simulator/README.md), so build that first:

```
diagnostics/build.sh sim
mathlib/build.sh sim
mathlib/build.sh sim64
xosera/build.sh sim
```

A few files in `mathlib/test` and `diagnostics/test` (`f32_hwbench.z80`, `f32_swbench.z80`, `respscope.z80`) are bench tools that no script builds. They were used on the real machine to take the measurements quoted in the documents.
