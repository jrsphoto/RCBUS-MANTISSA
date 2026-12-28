#!/usr/bin/env python3
"""Add the MC68882 model to a z88dk ticks source tree.

Four edits: declare the model in ticks.h, offer it each port ahead of the
built-in AM9511 in ticks.c, parse -fpu and -fputrace in ticks_main.c, and
add the object to the Makefile. Refuses to run twice, and fails loudly if
any anchor is missing rather than producing a half-patched tree.
"""
import sys, os

EDITS = [
    ("ticks.h",
     "// am9511\n",
     "// mc68882 (added for the RCBus-80 FPU card)\n"
     "extern int  c_fpu_base;\n"
     "extern int  c_fpu_trace;\n"
     "extern int  mc68882_out(int port, int value);\n"
     "extern int  mc68882_in(int port);\n"
     "extern void mc68882_reset(void);\n"
     "extern void mc68882_summary(void);\n"
     "\n"
     "// am9511\n"),

    # The FPU window overlaps the AM9511 at $42-$43, so it is offered first.
    ("ticks.c",
     "  if ( (val = apu_in(port)) != -1 ) return val;\n",
     "  if ( (val = mc68882_in(port)) != -1 ) return val;\n"
     "  if ( (val = apu_in(port)) != -1 ) return val;\n"),

    ("ticks.c",
     "  if ( apu_out(port,value) == 0 ) return;\n",
     "  if ( mc68882_out(port,value) == 0 ) return;\n"
     "  if ( apu_out(port,value) == 0 ) return;\n"),

    ("ticks_main.c",
     "        case 'l':\n",
     "        case 'f':\n"
     "          if ( strcmp(&argv[0][1], \"fpu\") == 0 ) {\n"
     "            c_fpu_base = strtol(argv[1], NULL, 16);\n"
     "            mc68882_reset();\n"
     "            atexit(mc68882_summary);\n"
     "          } else if ( strcmp(&argv[0][1], \"fputrace\") == 0 ) {\n"
     "            c_fpu_trace = 1;\n"
     "            argv--;\n"
     "            argc++;\n"
     "          }\n"
     "          break;\n"
     "        case 'l':\n"),

    ("ticks_main.c",
     '    printf("  -iochar X      Set port X to be character input/output\\n");\n',
     '    printf("  -iochar X      Set port X to be character input/output\\n");\n'
     '    printf("  -fpu X         Enable the MC68882 model, X = hex base port\\n");\n'
     '    printf("  -fputrace      Trace every MC68882 register access\\n");\n'),

    # Anchored on ticks_main.o alone, not on what precedes it, so the other
    # card's patch may already have inserted its own object on this line.
    ("Makefile",
     "ticks_main.o \\\n",
     "mc68882.o ticks_main.o \\\n"),
]

def main(tree):
    if not os.path.isfile(os.path.join(tree, "ticks.c")):
        sys.exit("not a ticks source tree: %s" % tree)
    if "mc68882_in" in open(os.path.join(tree, "ticks.c")).read():
        print("already patched, nothing to do")
        return
    for name, old, new in EDITS:
        path = os.path.join(tree, name)
        s = open(path).read()
        n = s.count(old)
        if n != 1:
            sys.exit("%s: expected exactly one match for the anchor, found %d:\n%r"
                     % (name, n, old))
        open(path, "w").write(s.replace(old, new))
        print("patched %s" % name)

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
