// Sortimo T-Boxx bin: geometry built from OpenSCAD built-ins only (T34).
//
// Why this file exists: OpenSCAD evaluates nested modules recursively, and a browser Web Worker has a small
// stack (WebKit: about 58 levels of nested built-in modules). BOSL2 replaces translate(), rotate(), multmatrix(),
// cube(), cylinder() and text() with wrapper modules (about 4 levels each), and attachable() costs about 10,
// so the bin's deep branches (label shelf text, holders) overflowed in WebKit workers.
//
// sortimo_bin.scad takes this file in with `use`, not `include`: BOSL2 is not visible here, so the transforms
// and primitives below are the built-ins. Everything that needs BOSL2 (rect, skin, prismoid VNFs, anchor
// matrices) is computed there with BOSL2 functions and passed in as data. Each module applies the same
// transforms, in the same order, as the BOSL2 module it replaces, so the geometry is unchanged.
//
// The dimensions a bin file may reassign (wall, bin_floor, top, grid_spacing) are passed in as arguments:
// this file has its own copy of dimensions.scad, and a top-level assignment in the including file does not
// reach it (a -D override does).

include <dimensions.scad>

// BOSL2 cube(s): _cube(s, center = true) moved by its anchor (default ALLNEG: +s/2; BOT: +s.z/2).
module _ncube(s) translate(s / 2) cube(s, center = true);
module _ncube_bot(s) translate([0, 0, s.z / 2]) cube(s, center = true);

// BOSL2 prismoid(): attachable(anchor) { down(h/2) vnf_polyhedron(vnf, convexity = 4) }.
// p = [vnf (anchored BOT), anchor matrix, h, TOP anchor point] from _prismoid_data() in sortimo_bin.scad.
module _nprismoid(p) multmatrix(p[1]) translate([0, 0, -p[2] / 2]) polyhedron(p[0][0], p[0][1], convexity = 4);

// BOSL2 text3d(txt, h, size, atype = "ycenter", anchor = CENTER + BOT); m = its anchor matrix.
module _ntext(txt, h, size, m)
    multmatrix(m) linear_extrude(height = h, center = true)
        text(txt, size = size, font = undef, halign = "center", valign = "center",
             spacing = 1.0, direction = "ltr", language = "en", script = "latin");

module _nbox(angle, pos, s) rotate(angle) translate(pos) _ncube(s);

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
                    translate([unit / 2, d - groove / 2, 0]) _ncube([arm, groove, depth]);
                    translate([d - groove / 2, unit / 2, 0]) _ncube([groove, arm, depth]);
                }
            }
}

// Rounded square outline (side s, corner radius r, $fn segments per circle), centered.
function _rr_ring(s, r, fn) = let(n = fn / 4, c = s / 2 - r)
    [for (k = [0:3]) let(cx = [-c, c, c, -c][k], cy = [-c, -c, c, c][k], a0 = 180 + 90 * k)
        for (i = [0:n]) [cx + r * cos(a0 + 90 * i / n), cy + r * sin(a0 + 90 * i / n)]];

// hole: the magnet recess VNF (BOSL2 cyl(), computed in sortimo_bin.scad).
module _nmagnet_holes(footprint, spacing, hole) {
    n    = [ceil(footprint.x), ceil(footprint.y)];
    ofs  = footprint_frac(footprint) * spacing / 2;
    translate([ofs.x, ofs.y, 0])
        for (i = [0 : n.x - 1], j = [0 : n.y - 1])
            translate([(i - (n.x - 1) / 2) * spacing, (j - (n.y - 1) / 2) * spacing, 0])
                polyhedron(hole[0], hole[1]);
}

// Stacking lip: (a + b) - c - d, all VNFs.
module _nlip(a, b, c, d)
    difference() {
        union() {
            polyhedron(a[0], a[1], convexity = 2);
            polyhedron(b[0], b[1], convexity = 2);
        }
        polyhedron(c[0], c[1], convexity = 2);
        polyhedron(d[0], d[1], convexity = 2);
    }

// Finger scoop along the edge turned by `angle`; fr = cavity size in that frame, clip = VNF. $fn comes from scoop().
// The fillet follows the floor outline: the flat wall (the block, as before T135), then at each end the corner
// chamfer (ch) from V, where the flat wall ends, to J, where the side wall starts, and a round end on the side wall:
// the fillet profile turned 45 degrees about J (radius r on the floor). The inner wall leans outward going up,
// so the chamfer piece and a piece through the side wall also fill the lean zone outside the floor outline.
// The corner pieces are cut from one 2D profile. The round end sweeps one $fn step (3.75 degrees) past the chamfer's
// normal, into the chamfer piece, which holds that part anyway. Ending exactly on the chamfer piece's end face left
// loose zero-volume sheets in the union: the two meshes don't match on that face (rotate(225) puts its points 1 ulp
// off in z; with an exact matrix one point still differs); with the overlap there is no shared face to match.
// The side-wall seam (all 90-degree turns) is one face shared by the round end and the side-wall piece. The result
// depends on the order of the corner pieces: with the chamfer piece first, that face kept a zero-volume sheet at some
// radii (T152: r = 9 with the radius-64 profile); round end and side-wall piece first, then the chamfer piece, left
// none in the radius sweeps. OpenSCAD unions the children in the order written, so keep this order.
// Finger scoops of one radius r on the edges at angles[i] (frames frs[i]), cut by one clip, with each corner's chamfer
// piece built once in bin coordinates (T166). corners = [[sx, sy], ...]: the corners (signs of x and y) that get a
// piece. Built per scoop, two neighbouring scoops each made the shared corner's piece from their own turn, and the
// copies differed in the last bits (thin flaps); one piece made by one scoop ended a float64 ulp away from where the
// other scoop's round end starts (needles: zero-area triangles at the scoop top, T158). Here the piece runs from J on
// the side wall (x = X) to V on the edge wall (y = Y) through a shear whose extrusion column is exactly V - J.
module _nscoop_group(c0, frs, angles, r, clip, wall, bin_floor, corners, ch = 7, leans = undef)
    intersection() {
        union() {
            for (i = [0 : 1 : len(angles) - 1]) _nscoop_body(frs[i], r, angles[i], wall, bin_floor, ch, leans == undef ? [true, true] : leans[i]);
            for (k = corners) multmatrix([[k.x, 0, 0, 0], [0, k.y, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]])
                translate([c0.x / 2, c0.y / 2 - ch, bin_floor + r])
                    multmatrix([[cos(225), 0, -ch, 0], [sin(225), 0, ch, 0], [0, 1, 0, 0], [0, 0, 0, 1]])
                        scale([r / 64, r / 64, 1]) linear_extrude(1) _nfill2d(r, 2 * wall + r / 4);
        }
        polyhedron(clip[0], clip[1], convexity = 2);
    }

// One scoop without its chamfer pieces (block - cylinder, round ends, side-wall lean zones), turned to its edge.
module _nscoop_body(fr, r, angle, wall, bin_floor, ch = 7, lean = [true, true])
    rotate(angle) {
        difference() {
            translate([-fr.x / 2 - wall, fr.y / 2 - r, bin_floor - 0.01]) _ncube([fr.x + 2 * wall, r + wall + r / 4, r + 0.01]);
            translate([0, fr.y / 2 - r, bin_floor + r]) rotate([0, 90, 0]) cylinder(h = fr.x + 4 * wall, r1 = r, r2 = r, center = true);
        }
        for (m = [0, 1]) mirror([m, 0, 0]) translate([fr.x / 2, fr.y / 2 - ch, bin_floor + r]) {
            rotate(270) scale(r / 64) rotate_extrude(angle = -48.75) _nfill2d(r, 0);
            // T171/T175: no lean pieces when both side walls have a scoop in this group (their bodies fill there)
            if (lean[m]) rotate(270) mirror([0, 1, 0]) rotate([90, 0, 0]) scale([r / 64, r / 64, 1]) linear_extrude(2 * wall) _nfill2d(r, 2 * wall);
        }
    }

module _nscoop(fr, r, angle, clip, wall, bin_floor, ch = 7)
    intersection() {
        rotate(angle) union() {
            difference() {
                translate([-fr.x / 2 - wall, fr.y / 2 - r, bin_floor - 0.01]) _ncube([fr.x + 2 * wall, r + wall + r / 4, r + 0.01]);
                translate([0, fr.y / 2 - r, bin_floor + r]) rotate([0, 90, 0]) cylinder(h = fr.x + 4 * wall, r1 = r, r2 = r, center = true);
            }
            for (m = [0, 1]) mirror([m, 0, 0]) translate([fr.x / 2, fr.y / 2 - ch, bin_floor + r]) {
                // round end about J, from the side wall (270 degrees) to the chamfer's normal (225) plus one step
                rotate(270) scale(r / 64) rotate_extrude(angle = -48.75) _nfill2d(r, 0);
                // the side wall's lean zone: the 270-degree profile pushed out through the wall
                rotate(270) mirror([0, 1, 0]) rotate([90, 0, 0]) scale([r / 64, r / 64, 1]) linear_extrude(2 * wall) _nfill2d(r, 2 * wall);
                // chamfer, J to V: inward normal at 225 degrees, lean zone on the outside (last: see above).
                // rotate(225)'s matrix, but with z-z = 1: rotate() uses the axis-angle formula, which gives
                // 0.9999999999999999 there. This piece is lifted after the turn, so that put its floor-tangent edge
                // 1.8e-15 mm above the floor, and dividers standing on that floor then kept their bottom faces
                // (zero-volume sheets, 8x6 with dividers; T152).
                multmatrix([[cos(225), -sin(225), 0, 0], [sin(225), cos(225), 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]])
                    rotate([90, 0, 0]) scale([r / 64, r / 64, 1]) linear_extrude(ch * sqrt(2)) _nfill2d(r, 2 * wall + r / 4);
            }
        }
        polyhedron(clip[0], clip[1], convexity = 2);
    }

// Scoop fillet profile in the (d, z) plane, d inward from the floor-level wall line; ext adds the lean zone d in [-ext, 0].
// Drawn at radius 64 with its top edge on z = 0; the caller scales it by r / 64 and lifts it to bin_floor + r (T152).
// OpenSCAD snaps 2D points to a 2^-27 grid, so the profile drawn at radius r could end 1.5e-9 mm under the block's top:
// zero-area triangles and edges on 4 triangles in the STL. Here the top is on z = 0 and r / 64 is exact. Radius 64, not
// 1: scaled by r, a radius-1 profile's snap would move the arc up to 1.2e-7 mm; this one stays within 5.4e-9 mm of the
// full-size profile for r = 3 to 30.
// 100 sides, not the block's 96: where the chamfer fillet crosses the flat one, equal facet heights would meet edge on edge.
module _nfill2d(r, ext) difference() {
    translate([-ext * 64 / r, -(r + 0.01) * 64 / r]) square([(r + ext) * 64 / r, (r + 0.01) * 64 / r]);
    translate([64, 0]) circle(64, $fn = 100);
}

// Dividers: px / py = [[position, prismoid data], ...] along X / Y, clipped by the VNF clip.
module _ndividers(px, py, clip)
    intersection() {
        union() {
            for (p = px) translate(p[0]) _nprismoid(p[1]);
            for (p = py) translate(p[0]) _nprismoid(p[1]);
        }
        polyhedron(clip[0], clip[1], convexity = 2);
    }

// ---- Divider label holders (G-12/G-13) ----
// Canonical holder: divider face in the plane y = 0, holder sticking out toward -y (into the compartment),
// centred on x = 0. The card drops in from the top into a pocket against the divider face; the front plate has
// a window (lips 1.2 mm on the sides and bottom, open at the top); the underside is a 45 deg chamfer (no support).
// The holder top is 2 mm under the divider top, the card top 0.3 mm under it; a notch in the divider exposes the
// card's back for a pinch grip.
// bottom_lip: the window's bottom lip (default `lip`); 0 leaves only the side rails in front of the card (vslot rails).
module divider_card_holder(card, div_top, lip = 1.2, plate = 0.8, floor_t = 1.0, bottom_lip = undef) {
    pk = card.z + 0.3; T = pk + plate;
    zp = div_top - card.y - 0.3; zt = div_top - 2; zb = zp - floor_t;
    L = card.x + 0.6 + 2 * lip;
    difference() {
        union() {
            translate([-L / 2, -T, zb]) _ncube([L, T + 0.01, zt - zb]);
            hull() {
                translate([-L / 2, -T, zb]) _ncube([L, T + 0.01, 0.01]);
                translate([-L / 2, 0, zb - T]) _ncube([L, 0.02, 0.01]);       // edge on the divider face: exact 45 deg
            }
        }
        translate([-card.x / 2 - 0.3, -pk, zp]) _ncube([card.x + 0.6, pk, zt - zp + 1]);
        translate([-card.x / 2 + lip, -T - 1, zp + (is_undef(bottom_lip) ? lip : bottom_lip)])
            _ncube([card.x - 2 * lip, T + 1 - pk + 0.01, zt - zp]);
    }
}
// holders: [x, y, angle, div_top, card length, entry]: holder origin on the divider face, rotation from canonical.
module _nholders(holders, cd, ct)
    for (h = holders) translate([h[0], h[1], 0]) rotate(h[2]) divider_card_holder([h[4], cd, ct], h[3]);
// The finger notch in the divider behind each holder (width w).
module _nnotches(holders, w, wall)
    for (h = holders) translate([h[0], h[1], 0]) rotate(h[2]) translate([-w / 2, -0.01, h[3] - 2]) _ncube([w, wall + 0.02, 10]);

// ---- Vertical card slot (label_style "vslot") ----
// The holder above on the inside of the label wall (shelf frame: label wall at +Y), turned by `angle` like the shelf.
// m (from sortimo_bin.scad) tilts the canonical holder about x so its back face lies in the wall's inner face, which
// leans outward going up: the pocket gap stays even, and the card leans on the wall.
module _nvslot(angle, m, card, ref, bottom_lip) rotate(angle) multmatrix(m) divider_card_holder(card, ref, bottom_lip = bottom_lip);
// A box in the same tilted frame (divider cut, lip channel): corner p, size s.
module _nvslot_box(angle, m, p, s) rotate(angle) multmatrix(m) translate(p) _ncube(s);

// Card frame on the shelf top (shelf frame: label edge at +Y). Pocket open toward the cavity (-Y), window above
// with 1.2 mm lips on the sides and back. rim = the bin's top outer size per unit (dimensions.scad `top`).
// ax: the card's center along the edge (T246: a label that yields at a corner; 0 as before).
module card_frame(fp_rot, y_front, z0, card, t, lip = 1.2, rim = top, ax = 0) {
    difference() {
        translate([-rim * fp_rot.x / 2, y_front, z0]) _ncube([rim * fp_rot.x, rim * fp_rot.y / 2 - y_front, t]);
        translate([-card.x / 2 - 0.3 + ax, y_front - 1, z0 - 0.01]) _ncube([card.x + 0.6, card.y + 0.3 + 1, card.z + 0.3 + 0.01]);
        translate([-card.x / 2 + lip + ax, y_front - 1, z0]) _ncube([card.x - 2 * lip, card.y - lip + 1, t + 1]);
    }
}

// Label shelf (prismoid data p, anchored TOP + BACK) with its text on the top face, plus the card frame (slot).
// moves: the three translations that place the shelf; tx = [show, text, size, text matrix, spin];
// frame = card_frame() arguments [fp_rot, y_front, z0, card, t, rim]. T246: ax = the card's center along the edge,
// tsh = the text's (a label that yields at a corner); 0 as before (p[3] is used as is then: it may hold a -0).
module _nlabel(angle, moves, p, tx, slot, frame, ax = 0, tsh = 0)
    rotate(angle) {
        translate(moves[0]) translate(moves[1]) translate(moves[2]) multmatrix(p[1]) {
            color([0, 1, 0]) translate([0, 0, -p[2] / 2]) polyhedron(p[0][0], p[0][1], convexity = 4);
            if (tx[0]) translate(tsh == 0 ? p[3] : p[3] + [tsh, 0, 0]) rotate(tx[4]) color("blue") _ntext(tx[1], 0.6, tx[2], tx[3]);
        }
        if (slot) color([0, 1, 0]) card_frame(frame[0], frame[1], frame[2], frame[3], frame[4], rim = frame[5], ax = ax);
    }

// T246: a shelf (text) or a card frame (slot) on one compartment face, in the face frame (rotate(angle): the face at +y
// = y0, the shelf lh deep toward -y, along the face x from s[0] to s[1]). Top at z0, 45 deg underside down to the face;
// yb = its back, past the face so it fuses (into the divider; into the outer wall, clipped there by the caller).
// slot: the card frame on top (drop thick, as card_frame(): pocket open toward -y, window with 1.2 mm lips), centered
// at cx. tx = [show, text, size, text matrix, spin], centered at tc and cut at the shelf's ends.
module _nface_label(slot, angle, s, y0, yb, lh, z0, drop, card, cx, tx, tc)
    rotate(angle) {
        yf = y0 - lh;
        // a slot's frame and shelf are one profile: a frame box resting on the shelf leaves two touching faces, which the
        // union can keep as a zero-thickness sliver (non-manifold edges in the STL)
        if (slot) color([0, 1, 0]) difference() {
            _nface_prism(s, [[yb, z0 + drop], [yf, z0 + drop], [yf, z0], [yb, z0 - (yb - yf)]]);
            translate([cx - card.x / 2 - 0.3, yf - 1, z0 - 0.01]) _ncube([card.x + 0.6, card.y + 0.3 + 1, card.z + 0.3 + 0.01]);
            translate([cx - card.x / 2 + 1.2, yf - 1, z0]) _ncube([card.x - 2.4, card.y - 1.2 + 1, drop + 1]);
        }
        else color([0, 1, 0]) _nface_prism(s, [[yb, z0], [yf, z0], [yb, z0 - (yb - yf)]]);
        if (tx[0] && len(tx[1]) > 0) color("blue") intersection() {
            translate([tc, yf + lh / 2, z0]) rotate(tx[4]) _ntext(tx[1], 0.6, tx[2], tx[3]);
            translate([s[0], yf, z0 - 1]) _ncube([s[1] - s[0], lh, 2]);
        }
    }
// the profile pr (points [y, z]) along the face from x = s[0] to s[1]
module _nface_prism(s, pr) translate([s[0], 0, 0]) rotate([90, 0, 90]) linear_extrude(s[1] - s[0]) polygon(pr);

// Printable label card (G-15); text matrix m from sortimo_bin.scad.
module _nlabel_card(txt, card, size, text_h, inset, m) {
    _ncube_bot([card.x, card.y, card.z]);
    if (len(txt) > 0) intersection() {
        translate([0, 0, card.z]) _ntext(txt, text_h, size, m);
        _ncube_bot([card.x - 2 * inset, card.y - 2 * inset, 10]);
    }
}

// Cullenect v2 click-label socket (T127), cutter in the shelf frame: s = socket size [w + 0.3, 11.3] centered at y = yc,
// floor at zf, open up to ztop; 0.2 mm ribs along both long sides from zf + 0.2 to zf + 0.6 stay solid. From the
// published Cullenect dimensions (Cullen J Webb, MIT), not its code.
module _ncullenect(angle, s, yc, zf, ztop, ax = 0) rotate(angle) translate([ax, yc, 0]) difference() {
    translate([0, 0, zf]) linear_extrude(ztop - zf) offset(r = 0.5, $fn = 48) square(s - [1, 1], center = true);
    for (k = [-1, 1]) translate([-s.x / 2 - 1, k * (s.y / 2 - 0.05) - 0.15, zf + 0.2]) cube([s.x + 2, 0.3, 0.4]);
}

// Cullenect vertical socket on a divider (T127), canonical frame as divider_card_holder: divider face y = 0, pad toward
// -y, centered on x = 0, label width w. Pad P = 1.6 mm, top 2 mm under the divider top, 1 mm floor, 45 deg underside.
// The socket follows the published Cullenect vertical socket (Cullen J Webb, MIT; its dimensions, not its code):
// from the pad face, 0.4 deep at w + 0.2, then 0.6 at w - 0.2 (the 0.2 mm ribs), then 0.4 at w + 0.6 (0.2 mm wall
// left to the divider); 11.3 + 1.4 tall at the face with a 45 deg ceiling going in. The label is pressed in flat.
module _nwedge_box(x, y, z0, t) polyhedron(
    [[x[0], y[0], z0], [x[1], y[0], z0], [x[1], y[1], z0], [x[0], y[1], z0],
     [x[0], y[0], t[0]], [x[1], y[0], t[0]], [x[1], y[1], t[1]], [x[0], y[1], t[1]]],
    [[0, 1, 2, 3], [4, 5, 1, 0], [7, 6, 5, 4], [5, 6, 2, 1], [6, 7, 3, 2], [7, 4, 0, 3]]);
// The socket negative alone: face at y = 0, going in along +y (1.4 deep), x centered, floor at z = 0.
module _ncul_vneg(w) {
    cz = function(d) 12.7 - d;                                          // 45 deg ceiling, d = depth from the face
    _nwedge_box([-(w + 0.2) / 2, (w + 0.2) / 2], [-0.01, 0.4], 0, [cz(-0.01), cz(0.4)]);
    _nwedge_box([-(w - 0.2) / 2, (w - 0.2) / 2], [0.39, 1.01], 0, [cz(0.39), cz(1.01)]);
    _nwedge_box([-(w + 0.6) / 2, (w + 0.6) / 2], [1.0, 1.4], 0, [cz(1.0), cz(1.4)]);
}
module divider_cullenect_socket(w, div_top, P = 1.6) {
    zt = div_top - 2; zs = zt - 14; zb = zs - 1.0;
    L = w + 3;
    difference() {
        union() {
            translate([-L / 2, -P, zb]) _ncube([L, P + 0.01, zt - zb]);
            hull() {
                translate([-L / 2, -P, zb]) _ncube([L, P + 0.01, 0.01]);
                translate([-L / 2, 0, zb - P]) _ncube([L, 0.02, 0.01]);
            }
        }
        translate([0, -P, zs]) _ncul_vneg(w);
    }
}
module _ncul_holders(holders)
    for (h = holders) translate([h[0], h[1], 0]) rotate(h[2]) divider_cullenect_socket(h[4], h[3]);
