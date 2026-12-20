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

function sortimo_bin_height(bin_height_sel) = bin_height_sel == 0 ? h63 : h95;

function footprint_frac(fp) = [fp.x - floor(fp.x + 0.001), fp.y - floor(fp.y + 0.001)];

function bin_floor_plan(fp) = [
    top * fp.x - taper - walls,
    top * fp.y - taper - walls
];

function bin_rim_plan(fp) = [
    top * fp.x - walls,
    top * fp.y - walls
];

// Effective cavity for insert layout (rim-level; tune via fit_clearance in accessories).
function insert_fit_plan(fp) = bin_rim_plan(fp);
