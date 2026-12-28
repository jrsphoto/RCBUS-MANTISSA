# Changelog

## Unreleased

- First public version.
- Board: rev C, one ATF22V10C GAL. The first board works. The current layout has an error and is being fixed.
- GAL: corrected 2026-12-26. An inverted chip-select term stopped every write reaching the FPU and could freeze the machine at boot. The `.jed` here is the corrected one, fuse checksum `7AA8`. Do not use one with checksum `7B2C`.
- Driver, 32-bit and 64-bit C math libraries, Xosera library, diagnostic and three demos.
