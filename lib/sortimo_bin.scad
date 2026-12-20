// Sortimo T-Boxx bin modules.

include <BOSL2/std.scad>
include <dimensions.scad>
include <divider_layout.scad>

// skin_slices: v1.3 used 10; the profiles only change size, so fewer slices give the same solid (verify).
skin_slices = is_undef(skin_slices) ? 10 : skin_slices;

// label_edge: "back" (v1.3), "front", "left", "right". magnets: false leaves the magnet recesses solid.
// label_text_facing: the bin side the reader stands on. "auto" = opposite the label edge (as v1.3: a back label
// reads from the front); the label's own edge turns the text 180 deg. Sides across the shelf are not allowed.
module sortimo_bin(footprint, zone_ratios, label_edge = "back", magnets = true, label_text_facing = "auto",
                   scoops = [], scoop_radius = 15,
                   stacking_lip = false, lip_height = 2.5, lip_clearance = 0.25,
                   label_style = "shelf", card_lengths = [30, 20], card_depth = 8, card_thickness = 0.5,
                   anchor = BOT, spin = 0, orient = UP) {
    edge_angle = label_edge == "back" ? 0 : label_edge == "left" ? 90 : label_edge == "front" ? 180 : label_edge == "right" ? 270
               : assert(false, str("label_edge must be back/front/left/right, got ", label_edge));
    side = (label_edge == "back" || label_edge == "front") ? 1 : 0;   // axis the shelf is at the end of
    fp_rot = side == 1 ? footprint : [footprint.y, footprint.x];     // footprint in the shelf's frame
    shelf_y0 = top * fp_rot.y / 2 - wall;                            // back face of the shelf (its frame)
    // label_style "slot" (G-11): the shelf drops by the card frame's thickness and a frame on top holds a card
    // that slides in from the cavity side. The card is the longest of card_lengths that fits the edge (Q30:
    // 30 and 20 mm); on an edge too short for any (half-cell edges) the label falls back to the text shelf.
    card_max = floor(top * fp_rot.x - walls - 16);
    lens = reverse(sort(card_lengths));
    fit_len = [for (l = lens) if (l <= card_max) l];
    want_slot = label && label_style == "slot";
    if (want_slot && len(fit_len) == 0)
        echo(str("WARNING: no label card fits the ", label_edge, " edge (max ", card_max, " mm, cards ", lens, "); using the text shelf"));
    slot = want_slot && len(fit_len) > 0;
    card = slot ? [fit_len[0], card_depth, card_thickness] : [0, 0, 0];
    drop = slot ? card.z + 0.3 + 0.8 : 0;                            // pocket (card + 0.3) + 0.8 mm top frame
    assert(!slot || card.y + 0.3 + 1 <= label_height, str("card depth ", card.y, " mm needs label_height >= ", card.y + 1.3));
    if (slot) echo(str("Label card (", label_edge, " edge): ", card.x, " x ", card.y, " x ", card.z, " mm"));
    opposite = [["back", "front"], ["front", "back"], ["left", "right"], ["right", "left"]];
    text_spin = label_text_facing == "auto" || label_text_facing == opposite[search([label_edge], opposite)[0]][1] ? 0
              : label_text_facing == label_edge ? 180
              : assert(false, str("label_text_facing must be auto, ", label_edge, " or ", opposite[search([label_edge], opposite)[0]][1],
                                  " for a ", label_edge, " label, got ", label_text_facing));
    rect0 = rect([top * footprint.x - taper - wall, top * footprint.y - taper - wall], chamfer = 7);
    rect1 = rect([top * footprint.x - taper, top * footprint.y - taper], chamfer = 7);
    rect2 = rect([top * footprint.x, top * footprint.y],  chamfer = 7);
    // Q31: with a stacking lip, `height` is the body and the lip sits on top. The outer wall keeps the taper of a
    // plain bin of the total height (rect1 at the floor -> rect2 at the lip top), so the fit-tested outer shell is
    // unchanged; rect2b is that outline at the body top (= rect2 without a lip).
    total_h = stacking_lip ? height + lip_height : height;
    rect2b = rect([top * footprint.x, top * footprint.y] - [1, 1] * taper * (1 - (height - bin_floor) / (total_h - bin_floor)), chamfer = 7);
    rect3 = rect([top * footprint.x - walls, top * footprint.y - walls], chamfer = 7);
    rect4 = rect([top * footprint.x - taper - walls, top * footprint.y - taper - walls], chamfer = 7);
    shell = skin([rect0, rect1, rect2b, rect3, rect4], z = [0, bin_floor, height, height, bin_floor], slices = skin_slices);
    attachable(anchor, spin, orient, size = [top * footprint.x, top * footprint.y, height]) {
        down(height / 2)
        // Plain difference(): the cutouts (z < 2.5) never touch dividers (z >= bin_floor) or the label shelf,
        // so this equals v1.3's diff()/tag("remove") without BOSL2's multi-pass tag evaluation.
        difference() {
            union() {
                vnf_polyhedron(shell);
                if (stacking_lip) stacking_lip(footprint, lip_height, lip_clearance);
                // Finger scoops (G-09): a concave fillet between floor and wall on each listed edge.
                for (e = scoops) {
                    r = min(scoop_radius, height - bin_floor - 2 - (label && e == label_edge ? label_height + 1 + drop : 0));
                    if (r >= 3) scoop(footprint, e, r);
                    else echo(str("WARNING: no room for a scoop on the ", e, " wall (radius ", r, " mm)"));
                }
                // With a label, dividers are capped at the shelf's top face (1 mm under the rim) everywhere, so
                // none stand above the label; inside the shelf strip they also stop at that face.
                difference() {
                    dividers(footprint, zone_ratios, label ? min(height * divider_height / 100, height - 1) : height * divider_height / 100);
                    if (label) zrot(edge_angle)
                        translate([-top * fp_rot.x, shelf_y0 - label_height, height - 1 - drop]) cube([2 * top * fp_rot.x, top * fp_rot.y, 2 + drop]);
                }
                if (label) {
                    // Clip to the outer wall: the shelf top is the full rim width, but 1 mm below the rim the
                    // tapered outer face is already inset (about 0.08 mm per side at 20 mm height).
                    intersection() {
                        zrot(edge_angle) {
                            translate([0, top * fp_rot.y / 2, height]) down(1 + drop) fwd(wall) label_shelf(fp_rot, label_height, text_spin, !slot);
                            if (slot) card_frame(fp_rot, shelf_y0 - label_height, height - 1 - drop, card, drop);
                        }
                        vnf_polyhedron(skin([rect1, rect2], z = [bin_floor, total_h], slices = 0));
                    }
                    // A divider parallel to the label edge that lands under the shelf leaves a sliver zone.
                    let(sgn = (label_edge == "back" || label_edge == "right") ? 1 : -1,
                        ds  = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor)[side]))
                    for (d = ds) if (sgn * d + wall / 2 > shelf_y0 - label_height)
                        echo(str("WARNING: divider at ", d, " mm sits under the ", label_edge, " label shelf"));
                }
            }
            // Half cells are always on +X / +Y (as v1.3); half bins are rotated to fit (G-02).
            base_cutout(footprint, groove = 2.25);
            if (magnets) magnet_holes(footprint);
        }
        children();
    }
}

// Native geometry; the rounded tube solids are computed once (same prismoid() calls rect_tube() makes).
module base_cutout(size, unit = 24, spacing = grid_spacing, depth = 2.5, groove = 2.25, r = 5.5, $fn = 72) {
    grid_n   = [floor(size.x) + 1, floor(size.y) + 1];
    grid_ofs = -footprint_frac(size) * spacing / 2;
    // Native rings: exactly the points BOSL2 prismoid(..., rounding) generates (checked with == in OpenSCAD),
    // without its ~140 ms of script work per call.
    outer = _rr_ring(unit, r, $fn);
    inner = _rr_ring(unit - 2 * groove, max(0, r - groove), $fn);
    arm = spacing - unit;
    translate([grid_ofs.x, grid_ofs.y, 0])
        for (i = [0 : grid_n.x - 1], j = [0 : grid_n.y - 1])
            translate([(i - (grid_n.x - 1) / 2) * spacing, (j - (grid_n.y - 1) / 2) * spacing, 0]) {
                difference() {
                    linear_extrude(depth) polygon(outer);
                    translate([0, 0, -0.01]) linear_extrude(depth + 0.02) polygon(inner);
                }
                for (d = [-5.5, 5.5]) {
                    translate([unit / 2, d - groove / 2, 0]) cube([arm, groove, depth]);
                    translate([d - groove / 2, unit / 2, 0]) cube([groove, arm, depth]);
                }
            }
}

// Rounded square outline (side s, corner radius r, $fn segments per circle), centered.
function _rr_ring(s, r, fn) = let(n = fn / 4, c = s / 2 - r)
    [for (k = [0:3]) let(cx = [-c, c, c, -c][k], cy = [-c, -c, c, c][k], a0 = 180 + 90 * k)
        for (i = [0:n]) [cx + r * cos(a0 + 90 * i / n), cy + r * sin(a0 + 90 * i / n)]];

module magnet_holes(footprint, spacing = grid_spacing) {
    n    = [ceil(footprint.x), ceil(footprint.y)];
    ofs  = footprint_frac(footprint) * spacing / 2;
    hole = cyl(h = 2, d1 = 28, d2 = 26, anchor = BOT);
    translate([ofs.x, ofs.y, 0])
        for (i = [0 : n.x - 1], j = [0 : n.y - 1])
            translate([(i - (n.x - 1) / 2) * spacing, (j - (n.y - 1) / 2) * spacing, 0])
                polyhedron(hole[0], hole[1]);
}

// zone_ratios = [x_spec, y_spec] — ratio strings (e.g. "1,2") or numeric lists.
// Dividers are placed and sized against the real cavity (the inner wall tapers outward from
// bin_floor to the rim), so zones have the requested clear widths at the floor and each divider
// overlaps the inner wall by wall/2 at every height, never reaching the outer face.
function _cavity_at(footprint, z) =
    bin_floor_plan(footprint) + [1, 1] * taper * (z - bin_floor) / (height - bin_floor);

function _divider_centers(ratios_spec, cavity) =
    let(w = [for (r = _as_ratios(ratios_spec)) max(1, r)], n = len(w))
    n < 2 ? [] :
    let(clear = cavity - (n - 1) * wall, total = _sum_list(w))
    [for (i = [1 : n - 1]) -cavity / 2 + clear * _prefix_sum(w, i) / total + (i - 0.5) * wall];

// Stacking (G-10). A bin's bottom (top*fp - 4) is smaller than the rim opening (top*fp - 3), so without help bins
// nest. The ledge (top face at the rim, opening top*fp - 6, 45 deg underside) carries the upper bin's bottom;
// the lip (above the rim, outer face = the rim's outer outline, so the footprint is unchanged) follows the upper
// bin's base chamfer (1.5 mm in over 4 mm) with lip_clearance per side and stops it sliding.
module stacking_lip(footprint, h, c, ledge = 1.5) {
    fp = top * footprint;
    up_bot = fp - [1, 1] * (taper + wall);                   // upper bin's bottom outline
    up_at = function(z) up_bot + [1, 1] * wall * z / bin_floor;   // its width z mm up (rect0 -> rect1 widens by wall)
    difference() {
        union() {
            let(in0 = taper * (1 - (height - bin_floor) / (height + h - bin_floor)))   // continues the plain-bin taper
                vnf_polyhedron(skin([rect(fp - [1, 1] * in0, chamfer = 7), rect(fp, chamfer = 7)], z = [height, height + h], slices = 0));
            vnf_polyhedron(skin([rect(fp - [1, 1] * (walls - 1), chamfer = 7), rect(fp - [1, 1] * (walls - 1), chamfer = 7)],
                                z = [height - ledge - 1, height], slices = 0));
        }
        vnf_polyhedron(skin([rect(up_bot + [2, 2] * c, chamfer = 7), rect(up_at(h) + [2, 2] * c, chamfer = 7)],
                            z = [height, height + h + 0.01], slices = 0));
        // ledge: open below (45 deg) to the inner wall, opening fp - walls - 2*ledge at the top
        vnf_polyhedron(skin([rect(fp - [1, 1] * (walls - 0.2), chamfer = 7), rect(fp - [1, 1] * (walls + 2 * ledge), chamfer = 7),
                             rect(fp - [1, 1] * (walls + 2 * ledge), chamfer = 7)],
                            z = [height - ledge - 1.01, height - 0.5, height + 0.01], slices = 0));
    }
}

function _edge_angle(e) = e == "back" ? 0 : e == "left" ? 90 : e == "front" ? 180 : e == "right" ? 270
    : assert(false, str("edge must be back/front/left/right, got ", e));

// Fillet along the inner wall of edge e (built at +Y, then turned), clipped like the dividers so it
// stays inside the wall at the chamfered corners.
module scoop(footprint, e, r, $fn = 96) {
    c0 = _cavity_at(footprint, bin_floor);
    c1 = _cavity_at(footprint, bin_floor + r);
    fr = (e == "back" || e == "front") ? c0 : [c0.y, c0.x];
    intersection() {
        zrot(_edge_angle(e)) difference() {
            translate([-fr.x / 2 - wall, fr.y / 2 - r, bin_floor - 0.01]) cube([fr.x + 2 * wall, r + wall, r + 0.01]);
            translate([0, fr.y / 2 - r, bin_floor + r]) rotate([0, 90, 0]) cylinder(r = r, h = fr.x + 4 * wall, center = true);
        }
        vnf_polyhedron(skin([rect(c0 + [wall, wall], chamfer = 7), rect(c1 + [wall, wall], chamfer = 7)],
                            z = [bin_floor - 0.01, bin_floor + r], slices = 0));
    }
}

module dividers(footprint, zone_ratios, height_top) {
    z1 = max(height_top, bin_floor + 1);      // v1.3 errored when divider top was below the floor
    c0 = _cavity_at(footprint, bin_floor);
    c1 = _cavity_at(footprint, z1);
    // Clip to the cavity grown by wall/2, same 7 mm corner chamfer: a divider end that lands in a
    // chamfered corner then stops inside the wall instead of poking through the outer face.
    clip = skin([rect(c0 + [wall, wall], chamfer = 7), rect(c1 + [wall, wall], chamfer = 7)],
                z = [bin_floor, z1], slices = 0);
    intersection() {
        union() {
            for (x = _divider_centers(zone_ratios[0], c0.x))
                translate([x, 0, bin_floor])
                    prismoid(size1 = [wall, c0.y + wall], size2 = [wall, c1.y + wall], h = z1 - bin_floor, anchor = BOT);
            for (y = _divider_centers(zone_ratios[1], c0.y))
                translate([0, y, bin_floor])
                    prismoid(size1 = [c0.x + wall, wall], size2 = [c1.x + wall, wall], h = z1 - bin_floor, anchor = BOT);
        }
        vnf_polyhedron(clip);
    }
}

// Printable label card (G-15): card_size plate with raised text kept `inset` from every edge (the holders'
// lips are 1.2 mm + 0.3 mm clearance), so it fits the outer slot (G-11) and the divider holders (G-12).
module label_card(txt, card = [30, 8, 0.5], size = 4, text_h = 0.6, inset = 1.5) {
    cube([card.x, card.y, card.z], anchor = BOT);
    if (len(txt) > 0) intersection() {
        up(card.z) text3d(txt, h = text_h, size = size, atype = "ycenter", anchor = CENTER + BOT);
        cube([card.x - 2 * inset, card.y - 2 * inset, 10], anchor = BOT);
    }
}

// Card frame on the shelf top (shelf frame: label edge at +Y). Pocket open toward the cavity (-Y), window above
// with 1.2 mm lips on the sides and back.
module card_frame(fp_rot, y_front, z0, card, t, lip = 1.2) {
    difference() {
        translate([-top * fp_rot.x / 2, y_front, z0]) cube([top * fp_rot.x, top * fp_rot.y / 2 - y_front, t]);
        translate([-card.x / 2 - 0.3, y_front - 1, z0 - 0.01]) cube([card.x + 0.6, card.y + 0.3 + 1, card.z + 0.3 + 0.01]);
        translate([-card.x / 2 + lip, y_front - 1, z0]) cube([card.x - 2 * lip, card.y - lip + 1, t + 1]);
    }
}

module label_shelf(footprint, width, text_spin = 0, show_text = true) {
    prismoid(size1 = [top * footprint.x - walls - width, .1], size2 = [top * footprint.x, width], shift = [0, -width / 2], h = width, chamfer1 = 0, chamfer2 = [7, 7, 0, 0], anchor = TOP + BACK)
        if (show_text) position(TOP) zrot(text_spin) color("blue") text3d(label_text, h = 0.6, size = text_size * 0.72, atype = "ycenter", anchor = CENTER + BOT);
}

