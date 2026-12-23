// T270 (A76): renders base_cutout's 2D section for one footprint and echoes sortimo_base_rings for it.
// Run by tests/base_rings_check.py, which compares the two.
include <../lib/dimensions.scad>
use <../lib/native.scad>
footprint_x = 1;
footprint_y = 1;
echo(BASE_RINGS = sortimo_base_rings([footprint_x, footprint_y]), SPACING = grid_spacing);
projection(cut = true) translate([0, 0, -1.25]) base_cutout([footprint_x, footprint_y]);
