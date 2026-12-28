# Event-level check of rev C glue timing against MC68882 25 MHz AC specs.
#
# Rewritten 2026-12-26 after the write path was found dead on the board. The
# previous version modelled the write strobe with the same line it used for the
# read strobe (strobe_end = t3_fall + 15, one expression for both), so a read
# and a write could not differ in it and the fault could not appear. Every edge
# relationship below that is marked MEASURED comes from analyzer captures on the
# first board, 200 MHz, 2.0 V threshold, recorded in
# docs/build-guide.md. The rest is still estimated and
# is marked so.
T = 1e3 / 18.432          # Z180 PHI period, 54.25 ns
H = T / 2

# MEASURED, relative to /FPU_CS falling, on reads and writes to $42:
#   read :  /RD already low at CS fall; /FPU_DS at +55..60; CS released at +325
#   write:  /WR falls +5 after CS; /FPU_DS never; CS released at +380
# So the Z180 leads chip select with /RD and trails it with /WR. That one
# asymmetry is the whole reason reads worked and writes did not.
RD_LEAD  = -25.0          # MEASURED: /RD low before /FPU_CS asserts
WR_TRAIL =   5.0          # MEASURED: /WR low after /FPU_CS asserts
CS_TCO   =   5.0          # MEASURED: /FPU_CS follows its clock edge by ~5 ns

def run(kind, ioc, iowait, gal, cs_term):
    """cs_term: 'selected' (fixed source) or 'unselected' (what was burned)."""
    tpd, tco = gal
    addr_valid = 25.0                     # ESTIMATED: Z180 tAD max
    iorq   = H + 15 if ioc == 1 else T + 15      # ESTIMATED
    strobe = iorq + (RD_LEAD if kind == 'read' else 0.0) + \
             (0.0 if kind == 'read' else WR_TRAIL)
    edges = [k * T for k in range(1, 40)]
    def next_edge(t, setup=4.5):
        return min(e for e in edges if e >= t + setup)
    cs_edge = next_edge(max(iorq + tpd, addr_valid + tpd))
    cs_on   = cs_edge + tco
    # S2 needs chip select in the state the compiled term asks for, plus the
    # strobe, at a clock edge.
    if cs_term == 'selected':
        s2_edge = next_edge(max(cs_on, strobe))
    else:
        # Only an edge BEFORE cs_on counts, and only if the strobe is already
        # low there. A write strobe is not, so there is no such edge.
        cands = [e for e in edges if e < cs_edge and e >= strobe + 4.5]
        s2_edge = min(cands) if cands else None
    if s2_edge is None:
        return None, cs_on
    s3_edge = s2_edge + T
    ds_on   = s3_edge + tco + tpd
    rw_change = strobe + tpd
    dsack = ds_on + 25.0                  # FPU max, param 19
    data_valid = ds_on + 45.0             # param 14 (read)
    wait_off = dsack + tpd
    t2_fall = T + H
    samples = [t2_fall + k * T for k in range(0, 40)]
    tws = 0
    t3_rise = None
    for s in samples[1:]:
        tws += 1
        if tws >= 1 + iowait and s >= wait_off + 5:
            t3_rise = s + H
            break
    t3_fall = t3_rise + H
    strobe_end = t3_fall + 15
    ds_off = strobe_end + tpd
    cs_off = next_edge(strobe_end) + tco
    addr_change = t3_fall + H + 5
    r = {}
    r['6B addr->DS (>=35)'] = ds_on - addr_valid
    r['8B CS->DS (>=20)'] = ds_on - cs_on
    r['10A/B RW->DS (>=25 wr, 5 rd)'] = ds_on - rw_change
    r['9A DS off->CS off (>=5)'] = cs_off - ds_off
    r['7A DS off->addr change (>=5)'] = addr_change - ds_off
    if kind == 'read':
        r['14 data setup at T3 fall (>=10)'] = t3_fall - data_valid
    r['cycle length (T-states)'] = round(t3_fall / T + 0.5, 1)
    return r, cs_on

def report(cs_term, label):
    print("=== chip-select term: %s (%s) ===" % (cs_term, label))
    anyfail = False
    for gal, name in (((7.5, 5.0), 'ATF22V10C-7'), ((10, 7), '-10'), ((15, 8), '-15')):
        for kind in ('read', 'write'):
            for ioc in (0, 1):
                for iow in (0, 1):
                    r, cs_on = run(kind, ioc, iow, gal, cs_term)
                    if r is None:
                        print(f"{name:12s} {kind:5s} IOC={ioc} IOWAIT={iow}  "
                              f"*** /DS IS NEVER GENERATED ***")
                        anyfail = True
                        continue
                    bad = [k for k, v in r.items() if '(>=' in k and
                           v < float(k.split('>=')[1].split()[0].rstrip(')'))]
                    body = ' '.join(f"{k.split()[0]}={v:.0f}" for k, v in r.items())
                    print(f"{name:12s} {kind:5s} IOC={ioc} IOWAIT={iow} ", body,
                          'FAIL:' + ','.join(b.split()[0] for b in bad) if bad else 'ok')
                    if bad: anyfail = True
    print("verdict:", "FAILURES ABOVE" if anyfail else "all cases ok")
    print()

report('unselected', 'what was burned, and what the board does now')
report('selected', 'the corrected source')
