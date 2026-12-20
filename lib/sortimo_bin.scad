// Sortimo T-Boxx bin modules.

include <BOSL2/std.scad>
include <dimensions.scad>
include <divider_layout.scad>

// skin_slices: v1.3 used 10; the profiles only change size, so fewer slices give the same solid (verify).
skin_slices = is_undef(skin_slices) ? 10 : skin_slices;

module sortimo_bin(footprint, zone_ratios, anchor = BOT, spin = 0, orient = UP) {
    rect0 = rect([top * footprint.x - taper - wall, top * footprint.y - taper - wall], chamfer = 7);
    rect1 = rect([top * footprint.x - taper, top * footprint.y - taper], chamfer = 7);
    rect2 = rect([top * footprint.x, top * footprint.y],  chamfer = 7);
    rect3 = rect([top * footprint.x - walls, top * footprint.y - walls], chamfer = 7);
    rect4 = rect([top * footprint.x - taper - walls, top * footprint.y - taper - walls], chamfer = 7);
    shell = skin([rect0, rect1, rect2, rect3, rect4], z = [0, bin_floor, height, height, bin_floor], slices = skin_slices);
    attachable(anchor, spin, orient, size = [top * footprint.x, top * footprint.y, height]) {
        down(height / 2)
        // Plain difference(): the cutouts (z < 2.5) never touch dividers (z >= bin_floor) or the label shelf,
        // so this equals v1.3's diff()/tag("remove") without BOSL2's multi-pass tag evaluation.
        difference() {
            union() {
                vnf_polyhedron(shell);
                dividers(footprint, zone_ratios, height * divider_height / 100);
                if (label) translate([0, top * footprint.y / 2, height]) down(1) fwd(wall) label_shelf(footprint, label_height);
            }
            base_cutout(footprint, groove = 2.25);
            magnet_holes(footprint);
        }
        children();
    }
}

// Native geometry; the rounded tube solids are computed once (same prismoid() calls rect_tube() makes).
module base_cutout(size, unit = 24, spacing = grid_spacing, depth = 2.5, groove = 2.25, r = 5.5, $fn = 72) {
    grid_n   = [floor(size.x) + 1, floor(size.y) + 1];
    grid_ofs = -footprint_frac(size) * spacing / 2;
    outer = prismoid(unit, unit, h = depth, rounding = r, anchor = BOT);
    inner = prismoid(unit - 2 * groove, unit - 2 * groove, h = depth + 0.02, rounding = max(0, r - groove), anchor = BOT);
    arm = spacing - unit;
    translate([grid_ofs.x, grid_ofs.y, 0])
        for (i = [0 : grid_n.x - 1], j = [0 : grid_n.y - 1])
            translate([(i - (grid_n.x - 1) / 2) * spacing, (j - (grid_n.y - 1) / 2) * spacing, 0]) {
                difference() {
                    polyhedron(outer[0], outer[1]);
                    down(0.01) polyhedron(inner[0], inner[1]);
                }
                for (d = [-5.5, 5.5]) {
                    translate([unit / 2, d - groove / 2, 0]) cube([arm, groove, depth]);
                    translate([d - groove / 2, unit / 2, 0]) cube([groove, arm, depth]);
                }
            }
}

module magnet_holes(footprint, spacing = grid_spacing) {
    n    = [ceil(footprint.x), ceil(footprint.y)];
    ofs  = footprint_frac(footprint) * spacing / 2;
    hole = cyl(h = 2, d1 = 28, d2 = 26, anchor = BOT);
    translate([ofs.x, ofs.y, 0])
        for (i = [0 : n.x - 1], j = [0 : n.y - 1])
            translate([(i - (n.x - 1) / 2) * spacing, (j - (n.y - 1) / 2) * spacing, 0])
                polyhedron(hole[0], hole[1]);
}

// zone_ratios = [x_spec, y_spec] — ratio strings (e.g. "1,2") or numeric lists
module dividers(footprint, zone_ratios, height) {
    x_span = base * footprint.x;
    y_span = base * footprint.y;
    for (f = divider_positions(zone_ratios[0]))
        translate([divider_center_offset(f, x_span), 0, 0])
            up(bin_floor) prismoid(
                size1 = [wall, footprint.y * base - wall],
                size2 = [wall, footprint.y * top - wall],
                h = height - bin_floor, anchor = BOT);
    for (f = divider_positions(zone_ratios[1]))
        translate([0, divider_center_offset(f, y_span), 0])
            up(bin_floor) prismoid(
                size1 = [footprint.x * base - wall, wall],
                size2 = [footprint.x * top - wall, wall],
                h = height - bin_floor, anchor = BOT);
}

module label_shelf(footprint, width) {
    prismoid(size1 = [top * footprint.x - walls - width, .1], size2 = [top * footprint.x, width], shift = [0, -width / 2], h = width, chamfer1 = 0, chamfer2 = [7, 7, 0, 0], anchor = TOP + BACK)
        position(TOP) color("blue") text3d(label_text, h = 0.6, size = text_size * 0.72, atype = "ycenter", anchor = CENTER + BOT);
}
