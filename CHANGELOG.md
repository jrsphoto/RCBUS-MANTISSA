# Changelog

## Unreleased

- First public version, with the driver, C math libraries, Xosera library, diagnostic, simulator and three demos.
- The board is rev C, with one ATF22V10C GAL. The first one works.
- New board layout on 2026-12-28, not built yet. It has one resistor pack instead of two, a smaller clock jumper and no spare header.
- Fixed the GAL on 2026-12-26. An inverted chip-select term blocked all writes to the FPU and could freeze the machine at boot. The fixed `.jed` has fuse checksum `7AA8`. Don't use one with checksum `7B2C`.
