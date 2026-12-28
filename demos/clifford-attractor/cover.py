"""Report how much of the pixel range the real MUL8SHR can reach.

Reads the coverage bitmap that src/mulcov.z80 filled in while running the
routine itself under the simulator.
"""
import sys
ram, cover, limit, what = sys.argv[1], int(sys.argv[2], 16), int(sys.argv[3]), sys.argv[4]
d = open(ram, 'rb').read()
hit = sum(1 for i in range(limit + 1) if d[cover + (i >> 3)] & (1 << (i & 7)))
print('  %-8s %d of %d reachable  %s' % (what, hit, limit + 1,
      'PASS' if hit == limit + 1 else 'FAIL, %d never drawn' % (limit + 1 - hit)))
