# Documentation

If you're building a card, go to the [build guide](build-guide.md). If you already have one and want to write software for it, start with the [programming guide](programming.md), then [writing fast code](writing-fast-code.md). [How it works](how-it-works.md) explains the hardware.

The rest is reference material:

| Page | Contents |
|---|---|
| [glue-logic.md](glue-logic.md) | GAL, switches, jumpers and headers, with a pin list for each part |
| [pin-mapping.md](pin-mapping.md) | FPU and RCBus pins |
| [bus-timing.md](bus-timing.md) | the FPU's setup and hold times |
| [io-map.md](io-map.md) | I/O ports for the FPU and for Xosera |
| [fpu-protocol.md](fpu-protocol.md) | commands, responses and operand transfers |
| [performance.md](performance.md) | measurements |
| [design-decisions.md](design-decisions.md) | why the card and software are built this way |
| [known-issues.md](known-issues.md) | unfinished work, plus some traps |

Comments in the code use labels like D11, F8 and H10. D numbers are in design-decisions.md and the others are in known-issues.md.

You'll also want two Motorola documents that I can't include here: the *MC68881/MC68882 Floating-Point Coprocessor User's Manual* (MC68881UM) and the MC68882 data sheet. Section numbers in these pages refer to the User's Manual.
