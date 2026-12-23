#!/usr/bin/env python3
"""T270 (A76): fails if sortimo_base_rings (lib/dimensions.scad) and base_cutout (lib/native.scad) ever disagree.

For every footprint 0.5..8 x 0.5..8 (half steps) it renders base_cutout's section at half its depth to SVG, finds each
ring by its inner hole (a closed outline as wide as it is deep and smaller than a cell), turns the hole centers into
cells from the -X / -Y edge of the bin's cells, and compares them with the grid of the echoed BASE_RINGS.
Usage: python3 tests/base_rings_check.py [openscad]   (default: openscad on PATH; env J = parallel runs, default 4)
Exit 0 and "PASS n footprints" when all agree; exit 1 with the footprints that differ."""
import os, re, sys, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
SCAD = os.path.join(HERE, "base_rings_check.scad")
OPENSCAD = sys.argv[1] if len(sys.argv) > 1 else "openscad"
NUM = r"-?\d+(?:\.\d+)?(?:e-?\d+)?"


def subpaths(svg):
    for d in re.findall(r'\bd="([^"]+)"', svg):
        for part in re.split(r"(?=M)", d):
            pts = [(float(x), float(y)) for x, y in re.findall(f"({NUM})[ ,]({NUM})", part)]
            if pts:
                yield pts


def check(fp, tmp):
    w, h = fp
    out = os.path.join(tmp, f"r_{w}_{h}.svg")
    p = subprocess.run([OPENSCAD, "-o", out, "-D", f"footprint_x={w}", "-D", f"footprint_y={h}", SCAD],
                       capture_output=True, text=True)
    m = re.search(r"BASE_RINGS = \[\[([^\]]*)\], \[([^\]]*)\]\], SPACING = (" + NUM + ")", p.stderr)
    if p.returncode or not m:
        return fp, f"render failed (rc {p.returncode}): {p.stderr.strip()[-300:]}"
    u = [float(v) for v in m.group(1).split(",")]
    v = [float(v) for v in m.group(2).split(",")]
    s = float(m.group(3))
    want = sorted((a, b) for a in u for b in v)
    got = []
    for pts in subpaths(open(out).read()):
        xs, ys = [q[0] for q in pts], [q[1] for q in pts]
        bw, bh = max(xs) - min(xs), max(ys) - min(ys)
        if abs(bw - bh) < 0.01 and bw < s / 2 - 1 and bw > s / 4:    # a ring's inner hole (19.5 mm today)
            cx, cy = (max(xs) + min(xs)) / 2, -(max(ys) + min(ys)) / 2  # SVG y points down
            got.append((round((cx + s * w / 2) / s, 3), round((cy + s * h / 2) / s, 3)))
    got.sort()
    miss, extra = sorted(set(want) - set(got)), sorted(set(got) - set(want))
    return fp, None if got == want else f"BASE_RINGS has {len(miss)} ring(s) base_cutout lacks (e.g. {miss[:3]}), "\
                                        f"base_cutout has {len(extra)} BASE_RINGS lacks (e.g. {extra[:3]})"


def main():
    fps = [(a / 2, b / 2) for a in range(1, 17) for b in range(1, 17)]
    fps = [(int(a) if a == int(a) else a, int(b) if b == int(b) else b) for a, b in fps]
    with tempfile.TemporaryDirectory() as tmp, ThreadPoolExecutor(int(os.environ.get("J", "4"))) as ex:
        bad = [(fp, e) for fp, e in ex.map(lambda f: check(f, tmp), fps) if e]
    for fp, e in bad:
        print(f"FAIL {fp[0]}x{fp[1]}: {e}")
    print(f"{'FAIL' if bad else 'PASS'} {len(fps) - len(bad)}/{len(fps)} footprints")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
