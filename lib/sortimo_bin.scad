// Sortimo T-Boxx bin modules.

include <BOSL2/std.scad>
include <dimensions.scad>
include <divider_layout.scad>

module sortimo_bin(footprint, zone_ratios, anchor = BOT, spin = 0, orient = UP) {
    rect0 = rect([top * footprint.x - taper - wall, top * footprint.y - taper - wall], chamfer = 7);
    rect1 = rect([top * footprint.x - taper, top * footprint.y - taper], chamfer = 7);
    rect2 = rect([top * footprint.x, top * footprint.y],  chamfer = 7);
    rect3 = rect([top * footprint.x - walls, top * footprint.y - walls], chamfer = 7);
    rect4 = rect([top * footprint.x - taper - walls, top * footprint.y - taper - walls], chamfer = 7);
    attachable(anchor, spin, orient, size = [top * footprint.x, top * footprint.y, height]) {
        union() {
            diff() {
                position(BOT) skin([rect0, rect1, rect2, rect3, rect4], z = [0, bin_floor, height, height, bin_floor], slices = 10) {
                    tag("remove") position(BOT) base_cutout(footprint, groove = 2.25);
                    dividers(footprint, zone_ratios, height * divider_height / 100);
                    if (label) position(TOP + BACK) down(1) fwd(wall) label_shelf(footprint, label_height);
                    magnet_holes(footprint);
                }
            }
        }
        children();
    }
}

module base_cutout(size, unit = 24, spacing = grid_spacing, depth = 2.5, groove = 2.25, r = 5.5, anchor = CENTER, spin = 0, orient = UP, $fn = 72) {
    grid_n   = [floor(size.x) + 1, floor(size.y) + 1];
    grid_ofs = -footprint_frac(size) * spacing / 2;
    translate([grid_ofs.x, grid_ofs.y, 0])
        grid_copies(n = grid_n, spacing = spacing)
            rect_tube(size = unit, h = depth, wall = groove, rounding = r) {
                position(RIGHT) ycopies(n = 2, spacing = 11) cuboid([spacing - unit, groove, depth], anchor = LEFT);
                position(BACK)  xcopies(n = 2, spacing = 11) cuboid([groove, spacing - unit, depth], anchor = FWD);
            }
}

module magnet_holes(footprint, spacing = grid_spacing) {
    n   = [ceil(footprint.x), ceil(footprint.y)];
    ofs = footprint_frac(footprint) * spacing / 2;
    translate([ofs.x, ofs.y, 0])
        grid_copies(n = n, spacing = spacing)
            tag("remove") position(BOT) cyl(h = 2, d1 = 28, d2 = 26, anchor = BOT);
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
