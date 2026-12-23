// Sortimo T-Boxx bin — shared dimensions and cavity helpers.
// Included by bin entry files and drug-box accessories. No geometry rendered.

grid_spacing = 52;
taper = 2.5;
base  = 49.25;
top   = base + taper;
wall  = 1.5;
walls = 2 * wall;
bin_floor = 4;
h63   = 63.5;
h95   = 95.5;

// sel: 0 = H63, 1 = H95, 2 = custom (mm). A custom height below min_h is raised to min_h with a WARNING.
function sortimo_bin_height(bin_height_sel, custom = h63, min_h = 15) =
    let(h = bin_height_sel == 0 ? h63 : bin_height_sel == 1 ? h95 : custom)
    h >= min_h ? h : echo(str("WARNING: bin height ", h, " mm is below the minimum ", min_h, " mm; using ", min_h)) min_h;

// Floor guard: at least 15 mm, and with a label the shelf (label_height, hung 1 mm below the rim)
// must clear the floor by 5 mm.
// drop: how far a slot-style shelf is lowered (card frame, G-11)
function sortimo_min_height(label, label_height, drop = 0) = max(15, label ? bin_floor + 5 + label_height + 1 + drop : 0);

// Label shelf depth: label_style "cullenect" needs at least 14 mm, 15 with a stacking lip (T127, specs/cullenect-plan.md),
// plus 1.5 - wt with a lip on a wall thinner than 1.5 (the socket stays 3.05 mm in from the rim there, so the shelf grows
// to keep the material under the socket's front edge); other styles use label_height as given. The planner must use the
// same rule.
function shelf_depth(label_style, label_height, stacking_lip, wt = wall) =
    label_style == "cullenect" ? max(label_height, stacking_lip ? 15 + max(0, wall - wt) : 14) : label_height;

function footprint_frac(fp) = [fp.x - floor(fp.x + 0.001), fp.y - floor(fp.y + 0.001)];

// T270 (A76): the base's ring lines per axis, in cells from the -X / -Y edge of the bin's cells (half strip on +X / +Y).
// The same grid and constants as base_cutout (lib/native.scad): floor(size) + 1 rings per axis, `spacing` apart, centered
// and shifted by -footprint_frac(size) * spacing / 2. tests/base_rings_check.py renders base_cutout and fails if the two
// ever disagree. E.g. [1.5, 2] -> [[0, 1], [0, 1, 2]]; [0.5, 0.5] -> [[0], [0]].
function sortimo_base_rings(fp, spacing = grid_spacing) =
    let(n = [floor(fp.x) + 1, floor(fp.y) + 1], ofs = -footprint_frac(fp) * spacing / 2)
    [for (a = [0, 1]) [for (i = [0 : n[a] - 1]) ((i - (n[a] - 1) / 2) * spacing + ofs[a] + fp[a] * spacing / 2) / spacing]];
// T270 (A76): support. An axis with one ring line (0.5 cells) seats on that line alone and stands on the floor's ribs under
// its half strip, which are there only if the case has a node line one cell beyond the ring on the strip's side. Same
// frame as sortimo_base_rings; the planner checks these lines against the case's node lines like the ring lines.
function sortimo_base_support(fp, spacing = grid_spacing) =
    [for (r = sortimo_base_rings(fp, spacing)) len(r) == 1 ? [r[0] + 1] : []];

// wt: wall thickness (T137; default wall = v1.3's 1.5)
function bin_floor_plan(fp, wt = wall) = [
    top * fp.x - taper - 2 * wt,
    top * fp.y - taper - 2 * wt
];

function bin_rim_plan(fp) = [
    top * fp.x - walls,
    top * fp.y - walls
];

// Effective cavity for insert layout (rim-level; tune via fit_clearance in accessories).
function insert_fit_plan(fp) = bin_rim_plan(fp);
