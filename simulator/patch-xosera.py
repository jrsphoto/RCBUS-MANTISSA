#!/usr/bin/env python3
"""Add the Xosera model to a z88dk ticks source tree.

Four edits: declare the model in ticks.h, offer it each port in ticks.c,
parse -xosera and -xoseratrace in ticks_main.c, and add the object to the
Makefile. Refuses to run twice, and fails loudly if any anchor is missing
rather than producing a half-patched tree.

The anchors are chosen so this composes with the FPU card's own
patch-ticks.py in simulator/: either script may be
run first, and a demo that drives both cards runs both on one tree.
"""
import sys, os

EDITS = [
    ("ticks.h",
     "// am9511\n",
     "// xosera (added for the RCBus-80 FPU card's demos)\n"
     "extern int  c_xosera_base;\n"
     "extern int  c_xosera_trace;\n"
     "extern int  xosera_out(int port, int value);\n"
     "extern int  xosera_in(int port);\n"
     "extern void xosera_reset(void);\n"
     "extern void xosera_summary(void);\n"
     "\n"
     "// am9511\n"),

    ("ticks.c",
     "  if ( (val = apu_in(port)) != -1 ) return val;\n",
     "  if ( (val = xosera_in(port)) != -1 ) return val;\n"
     "  if ( (val = apu_in(port)) != -1 ) return val;\n"),

    ("ticks.c",
     "  if ( apu_out(port,value) == 0 ) return;\n",
     "  if ( xosera_out(port,value) == 0 ) return;\n"
     "  if ( apu_out(port,value) == 0 ) return;\n"),

    # ticks already has a case 'x', for -x <symbolfile>. A second one will
    # not compile, so these fold into it and keep the original behaviour as
    # the fallback.
    ("ticks_main.c",
     "        case 'x':\n"
     "          read_symbol_file(argv[1]);\n"
     "          break;\n",
     "        case 'x':\n"
     "          if ( strcmp(&argv[0][1], \"xosera\") == 0 ) {\n"
     "            c_xosera_base = strtol(argv[1], NULL, 16);\n"
     "            xosera_reset();\n"
     "            atexit(xosera_summary);\n"
     "          } else if ( strcmp(&argv[0][1], \"xoseratrace\") == 0 ) {\n"
     "            c_xosera_trace = 1;\n"
     "            argv--;\n"
     "            argc++;\n"
     "          } else {\n"
     "            read_symbol_file(argv[1]);\n"
     "          }\n"
     "          break;\n"),

    ("ticks_main.c",
     '    printf("  -iochar X      Set port X to be character input/output\\n");\n',
     '    printf("  -iochar X      Set port X to be character input/output\\n");\n'
     '    printf("  -xosera X      Enable the Xosera model, X = hex base port\\n");\n'
     '    printf("  -xoseratrace   Trace every Xosera register access\\n");\n'),

    # Anchored on ticks_main.o alone, not on what precedes it, so the other
    # card's patch may already have inserted its own object on this line.
    ("Makefile",
     "ticks_main.o \\\n",
     "xosera.o ticks_main.o \\\n"),
]

def main(tree):
    if not os.path.isfile(os.path.join(tree, "ticks.c")):
        sys.exit("not a ticks source tree: %s" % tree)
    if "xosera_in" in open(os.path.join(tree, "ticks.c")).read():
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
