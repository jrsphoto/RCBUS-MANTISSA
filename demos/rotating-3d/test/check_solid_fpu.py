# Check the FPU solid's arithmetic against the same sums done here.
#
# The program is built with -DSIM, which fixes the two angles and stops after
# one frame, and run under the two-card simulator. This then reads the screen
# positions and the per-face shade out of the memory dump and compares them
# with the same calculation written separately, from the same vertex data.
#
# Two reference runs, because the two paths genuinely differ:
#
#   float32  what solid_sw.c computes, since C floats are single precision
#   float64  closer to what the card does, because the MC68882 works in 80-bit
#            extended internally and only rounds when a result is stored
#
# So the FPU answer is expected to sit between the two, and a disagreement of
# one pixel with the float32 run is not a fault: it is the extra precision.
# What would be a fault is a vertex in the wrong place, a face shaded from the
# wrong normal, or a face drawn that should have been culled, and those show
# up as disagreements of many pixels or whole shade steps.
#
# Usage: python3 -I test/check_solid_fpu.py build/solidsim_ram.bin \
#                build/solidsim.map build/solid_data.inc
import sys, struct, re, math

ram, mapf, inc = sys.argv[1], sys.argv[2], sys.argv[3]

ANG_A, ANG_B = 0.6, 0.4        # what the -DSIM build sets; see solid_fpu.z80
DIST, SCALE, SCR_CX, SCR_CY, NSHADE = 4.0, 380.0, 160, 120, 13

def f32(x):                    # round a Python float to single precision
    return struct.unpack('<f', struct.pack('<f', x))[0]

# --- the shape, from the same file the program assembles ---------------------
text = open(inc).read()
def table(name):
    body = text.split(name + ":\n", 1)[1].split("\n\n", 1)[0]
    out = []
    for line in body.strip().splitlines():
        b = re.findall(r'0([0-9A-Fa-f]{2})h', line)
        out.append(struct.unpack('<f', bytes(int(x, 16) for x in b))[0])
    return out
sx, sy, sz = table("VTX"), table("VTY"), table("VTZ")
faces = []
for line in text.split("FACE:\n", 1)[1].strip().splitlines():
    a, b, c = (int(v) // 4 for v in re.findall(r'(\d+)', line.split(";")[0]))
    faces.append((a, b, c))
NVERT, NFACE = len(sx), len(faces)

# --- where the program put its answers ---------------------------------------
sym = dict(re.findall(r'^(\w+) *= *\$([0-9A-Fa-f]+) ', open(mapf).read(), re.M))
mem = open(ram, 'rb').read()
def addr(n):
    if n not in sym:
        sys.exit("no %s in the map file" % n)
    return int(sym[n], 16)
got_x = struct.unpack_from('<%dh' % NVERT, mem, addr("SPX"))
got_y = struct.unpack_from('<%dh' % NVERT, mem, addr("SPY"))
got_s = list(mem[addr("SIM_SHADE"):addr("SIM_SHADE") + NFACE])

# --- the same arithmetic, twice ----------------------------------------------
def run(r):                    # r rounds to the precision being modelled
    ca, sa = r(math.cos(ANG_A)), r(math.sin(ANG_A))
    cb, sb = r(math.cos(ANG_B)), r(math.sin(ANG_B))
    rx, ry, rz, px, py = [], [], [], [], []
    for i in range(NVERT):
        x, y, z = sx[i], sy[i], sz[i]
        x1 = r(r(x * ca) + r(z * sa))
        z1 = r(r(z * ca) - r(x * sa))
        y1 = r(r(y * cb) - r(z1 * sb))
        z1 = r(r(z1 * cb) + r(y * sb))
        w = r(SCALE / r(DIST + z1))
        rx.append(x1); ry.append(y1); rz.append(z1)
        px.append(SCR_CX + int(r(x1 * w)))
        py.append(SCR_CY + int(r(y1 * w)))
    shade = []
    for a, b, c in faces:
        ux, uy, uz = r(rx[b]-rx[a]), r(ry[b]-ry[a]), r(rz[b]-rz[a])
        vx, vy, vz = r(rx[c]-rx[a]), r(ry[c]-ry[a]), r(rz[c]-rz[a])
        nx = r(r(uy*vz) - r(uz*vy))
        ny = r(r(uz*vx) - r(ux*vz))
        nz = r(r(ux*vy) - r(uy*vx))
        if nz >= 0.0:
            shade.append(0)            # culled, and the program records 0
            continue
        ln = r(math.sqrt(r(r(r(nx*nx) + r(ny*ny)) + r(nz*nz))))
        s = 1 + int(r(r(-nz / ln) * float(NSHADE - 1)))
        shade.append(max(1, min(NSHADE, s)))
    return px, py, shade, rx, ry, rz

ref32 = run(f32)
ref64 = run(lambda v: v)

# --- compare ------------------------------------------------------------------
bad = 0
print("  %d vertices, %d faces, angles %.1f and %.1f radians"
      % (NVERT, NFACE, ANG_A, ANG_B))

for nm, ref in (("float32 (what the C does)", ref32), ("float64", ref64)):
    dx = [abs(got_x[i] - ref[0][i]) for i in range(NVERT)]
    dy = [abs(got_y[i] - ref[1][i]) for i in range(NVERT)]
    print("  against %-26s worst x %d px, worst y %d px, %d of %d vertices exact"
          % (nm, max(dx), max(dy),
             sum(1 for i in range(NVERT) if not dx[i] and not dy[i]), NVERT))

worst = max(max(abs(got_x[i] - ref64[0][i]), abs(got_y[i] - ref64[1][i]))
            for i in range(NVERT))
if worst > 1:
    print("  FAIL: a vertex is %d pixels from where the same sums put it" % worst)
    for i in range(NVERT):
        if (abs(got_x[i] - ref64[0][i]) > 1 or abs(got_y[i] - ref64[1][i]) > 1):
            print("        vertex %2d: card (%d, %d), here (%d, %d)"
                  % (i, got_x[i], got_y[i], ref64[0][i], ref64[1][i]))
    bad += 1

# Culling has to agree exactly: a face is either drawn or it is not, and the
# normal's z is nowhere near zero for this shape at this angle.
cull_card = [s != 0 for s in got_s]
for nm, ref in (("float32", ref32), ("float64", ref64)):
    ref_cull = [s != 0 for s in ref[2]]
    wrong = [f for f in range(NFACE) if cull_card[f] != ref_cull[f]]
    print("  culling against %-10s %d of %d faces drawn here, %d on the card, "
          "%d disagree" % (nm, sum(ref_cull), NFACE, sum(cull_card), len(wrong)))
    if wrong and nm == "float64":
        print("  FAIL: faces %s" % wrong[:10])
        bad += 1

ds = [abs(got_s[f] - ref64[2][f]) for f in range(NFACE) if cull_card[f]]
print("  shading: worst %d step of %d, %d of %d drawn faces exact"
      % (max(ds), NSHADE, sum(1 for d in ds if d == 0), len(ds)))
if max(ds) > 1:
    print("  FAIL: a face is %d shade steps out" % max(ds))
    bad += 1

# The software version guards against a zero-length normal and this one does
# not, on the grounds that rotation cannot change a normal's length, so if no
# face of the object is degenerate then none ever will be. Check that here,
# once, rather than paying for it on every face of every frame.
lens = []
for a, b, c in faces:
    u = [sx[b]-sx[a], sy[b]-sy[a], sz[b]-sz[a]]
    v = [sx[c]-sx[a], sy[c]-sy[a], sz[c]-sz[a]]
    n = [u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0]]
    lens.append(math.sqrt(sum(t*t for t in n)))
print("  shortest face normal on the unrotated object: %.5f (zero would divide "
      "by zero)" % min(lens))
if min(lens) < 1e-4:
    print("  FAIL: the object has a degenerate face, so the length guard is needed")
    bad += 1

print("  PASS" if not bad else "  FAILED %d check(s)" % bad)
sys.exit(1 if bad else 0)
