// Sortimo T-Boxx bin modules.

include <BOSL2/std.scad>
include <rules.scad>
// Geometry from OpenSCAD built-ins (`use`, so BOSL2's wrappers don't apply there); see native.scad (T34).
// Its modules get wall, bin_floor, top and grid_spacing as arguments from here (see its header).
use <native.scad>

// skin_slices: v1.3 used 10; the profiles only change size, so fewer slices give the same solid (verify).
skin_slices = is_undef(skin_slices) ? 10 : skin_slices;

// label_edge: "back" (v1.3), "front", "left", "right". magnets: false leaves the magnet recesses solid.
// label_text_facing: the bin side the reader stands on. "auto" = opposite the label edge (as v1.3: a back label
// reads from the front); the label's own edge turns the text 180 deg. Sides across the shelf are not allowed.
module sortimo_bin(footprint, zone_ratios, label_edge = "back", magnets = true, label_text_facing = "auto",
                   scoops = [], scoop_radius = 15,
                   stacking_lip = false, lip_height = 2.5, lip_clearance = 0.25,
                   label_style = "shelf", card_lengths = [30, 20], card_depth = 8, card_thickness = 0.5,
                   divider_labels = [], anchor = BOT, spin = 0, orient = UP, vslot_bottom_lip = 1.2,
                   wall_thickness = wall, divider_thickness = wall, cullenect_width = 0, divider_label_style = "card",
                   labels = []) {
    // T137: wt = wall thickness. The outer shell and the base never move: the wall grows inward and everything
    // inside follows the cavity. dt = divider thickness. `wall` (1.5) stays where v1.3's fit-tested base
    // geometry uses it: rect0 and the upper bin's base in the stacking lip.
    // T216: the decisions come from sortimo_bin_plan (lib/rules.scad); sortimo_rules.scad echoes the same plan.
    P = sortimo_bin_plan(footprint, zone_ratios, label_edge, scoops, scoop_radius, stacking_lip, lip_height, label_style,
                         card_lengths, card_depth, card_thickness, divider_labels, wall_thickness, divider_thickness,
                         cullenect_width, divider_label_style, labels = labels, label_text_facing = label_text_facing);
    wt = _pv(P, "wt");
    dt = _pv(P, "dt");
    edge_angle = _pv(P, "edge_angle");
    side = _pv(P, "side");
    div_top = _pv(P, "div_top");
    fp_rot = _pv(P, "fp_rot");
    shelf_y0 = _pv(P, "shelf_y0");
    lh = _pv(P, "lh");
    want_cul = _pv(P, "want_cul");
    cul_max = _pv(P, "cul_max");
    cul_n = _pv(P, "cul_n");
    cul_w = _pv(P, "cul_w");
    cul_need = _pv(P, "cul_need");
    cul_fix_wt = _pv(P, "cul_fix_wt");
    cul = _pv(P, "cul");
    cul_y = _pv(P, "cul_y");
    cul_z = _pv(P, "cul_z");
    card_max = _pv(P, "card_max");
    lens = _pv(P, "lens");
    fit_len = _pv(P, "fit_len");
    want_slot = _pv(P, "want_slot");
    slot = _pv(P, "slot");
    card = _pv(P, "card");
    drop = _pv(P, "drop");
    want_vslot = _pv(P, "want_vslot");
    vcav = _pv(P, "vcav");
    vR = _pv(P, "vR");
    vT = _pv(P, "vT");
    vzp = _pv(P, "vzp");
    vmax = _pv(P, "vmax");
    fit_v = _pv(P, "fit_v");
    vslot = _pv(P, "vslot");
    vcard = _pv(P, "vcard");
    lsgn = _pv(P, "lsgn");
    div_tops = _pv(P, "div_tops");
    dcul = _pv(P, "dcul");
    holders = _pv(P, "holders");
    dholders = _pv(P, "dholders");
    oholders = _pv(P, "oholders");
    scoop_r0 = _pv(P, "scoop_r0");
    scoop_c0 = _pv(P, "scoop_c0");
    scoop_span = _pv(P, "scoop_span");
    scoop_opp = _pv(P, "scoop_opp");
    scoop_rs = _pv(P, "scoop_rs");
    msg_top = _pv(P, "msg_top");
    msg_channels = _pv(P, "msg_channels");
    msg_cards = _pv(P, "msg_cards");
    msg_scoops = _pv(P, "msg_scoops");
    msg_vslot = _pv(P, "msg_vslot");
    msg_shelf = _pv(P, "msg_shelf");
    messages = _pv(P, "messages");
    // T246: what is built, as lists (lib/rules.scad fills them from `labels`, or from the old params as before).
    // LS: whole-side labels (keyed records); WV vslot ones, WL the ones with a shelf (shelf, slot, cullenect),
    // WU Cullenect, WSC the ones whose box keeps the scoops clear. hc / hu: card / Cullenect holders on dividers;
    // ol: [holder, Cullenect?] on outer walls; LF: shelves and slots on compartment faces; tops2: divider tops [x, y].
    LS = _pv(P, "lab_side");
    WV = [for (w = LS) if (_pv(w, "kind") == "vslot") w];
    WL = [for (w = LS) if (_pv(w, "kind") != "vslot") w];
    WU = [for (w = LS) if (_pv(w, "kind") == "cullenect") w];
    WSC = [for (w = LS) if (_pv(w, "kind") == "vslot" || _pv(w, "kind") == "slot") w];
    anyv = len(WV) > 0;
    hc = _pv(P, "lab_hc");
    hu = _pv(P, "lab_hu");
    ol = _pv(P, "lab_ol");
    LF = _pv(P, "lab_face");
    tops2 = _pv(P, "div_tops2");
    labels_on = _pv(P, "labels_on");
    for (m = msg_top) echo(m);
    if (plan_echo) echo(PLAN = sortimo_plan_echo(P));
    // canonical holder (face y = 0, toward -y) -> tilted onto the wall's inner face, pivot at height vR; per
    // whole-side vslot record w (ax: its center along the wall, 0 unless it yields at a corner)
    vm = function(w) move([_pv(w, "ax"), _pv(w, "vy") / 2, _pv(w, "vR")]) * xrot(-atan(taper / 2 / (height - bin_floor)))
                     * move([0, 0, -_pv(w, "vR")]);
    // Divider label holders (G-12/G-13): one per entry [col, row, face]; col 0 = leftmost (-X), row 0 = front (-Y),
    // face = the compartment's left/right/front/back side, which must be a divider. Bad entries: WARNING, skipped.
    dl_notch = 12;   // finger notch in the divider behind the card
    // An outer-wall holder stands in the vslot frame: back face in the wall's inner face, tilted with the wall
    // (it leans outward going up), pivot at the holder's reference top h[3]. along = its center along the wall.
    o_tilt = -atan(taper / 2 / (height - bin_floor));
    o_m = function(h) let(along = h[0] * cos(h[2]) + h[1] * sin(h[2]), c = _cavity_at(footprint, h[3], wt),
                          W = (h[2] == 0 || h[2] == 180) ? c.y : c.x)
                      move([along, W / 2, h[3]]) * xrot(o_tilt) * move([0, 0, -h[3]]);
    // With a lip, the ledge overhangs the holder's open top: a drop channel through the ledge over the card's
    // pocket (as vslot), from the pocket floor up, cavity side of the wall plane only (never the outer face).
    // ol: [h, u], u = a Cullenect socket.
    module _o_channels() for (q = ol) rotate(q[0][2]) multmatrix(o_m(q[0]))
        translate([-(_holder_channel(q[0][4], q[1])) / 2, -(q[1] ? 1.6 : card_thickness + 1.1), q[0][3] - (q[1] ? 2 + 14 + 1.5 : card_depth + 0.3) - 0.01])
            _ncube([_holder_channel(q[0][4], q[1]), q[1] ? 1.6 : card_thickness + 1.1, (q[1] ? 2 + 14 + 1.5 : card_depth + 0.3) + lip_height + 10]);
    for (m = msg_channels) echo(m);
    for (m = msg_cards) echo(m);
    if (dl_debug) for (h = holders) echo(str("DLH ", h));
    // T218: lib/rules.scad (LIMITS reads the same rule). With a labels list, each label record carries its own spin.
    text_spin = labels_on ? 0 : sortimo_text_spin(label_edge, label_text_facing);
    rect0 = rect([top * footprint.x - taper - wall, top * footprint.y - taper - wall], chamfer = 7);
    rect1 = rect([top * footprint.x - taper, top * footprint.y - taper], chamfer = 7);
    rect2 = rect([top * footprint.x, top * footprint.y],  chamfer = 7);
    // Q31: with a stacking lip, `height` is the body and the lip sits on top. The outer wall keeps the taper of a
    // plain bin of the total height (rect1 at the floor -> rect2 at the lip top), so the fit-tested outer shell is
    // unchanged; rect2b is that outline at the body top (= rect2 without a lip).
    total_h = stacking_lip ? height + lip_height : height;
    rect2b = rect([top * footprint.x, top * footprint.y] - [1, 1] * taper * (1 - (height - bin_floor) / (total_h - bin_floor)), chamfer = 7);
    rect3 = rect([top * footprint.x - 2 * wt, top * footprint.y - 2 * wt], chamfer = 7);
    rect4 = rect([top * footprint.x - taper - 2 * wt, top * footprint.y - taper - 2 * wt], chamfer = 7);
    shell = skin([rect0, rect1, rect2b, rect3, rect4], z = [0, bin_floor, height, height, bin_floor], slices = skin_slices);
    // The cavity grown by wt / 2 per side (A69 idea 3: built once): clips the outer-wall holders and the label shelves.
    in_clip = skin([rect(_cavity_at(footprint, bin_floor, wt) + [wt, wt], chamfer = 7),
                    rect(_cavity_at(footprint, height, wt) + [wt, wt], chamfer = 7)], z = [bin_floor, height], slices = 0);
    // Scoops of one radius are built together, each corner's chamfer piece once (T166).
    module _scoops() {
        for (m = msg_scoops) echo(m);
        rs = [for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] >= 3 && len([for (j = [0 : 1 : i - 1]) if (scoop_rs[j] == scoop_rs[i]) j]) == 0) scoop_rs[i]];
        for (r = rs) scoop_group(footprint, [for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] == r) scoops[i]], r, wt = wt,
                                 others = [for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] >= 3 && scoop_rs[i] != r) [scoops[i], scoop_rs[i]]]);
    }
    // T34: default calls (anchor BOT, spin 0, orient UP, no children) skip attachable(): attachable(BOT) then
    // down(height / 2) is the identity, and attachable() costs about 10 nesting levels (see native.scad).
    module _body()
        // Plain difference(): the cutouts (z < 2.5) never touch dividers (z >= bin_floor) or the label shelf,
        // so this equals v1.3's diff()/tag("remove") without BOSL2's multi-pass tag evaluation.
        difference() {
            union() {
                if (!(stacking_lip && anyv)) polyhedron(shell[0], shell[1], convexity = 2);
                if (stacking_lip && !anyv && len(ol) == 0) stacking_lip(footprint, lip_height, lip_clearance, wt = wt);
                if (stacking_lip && !anyv && len(ol) > 0) difference() {
                    stacking_lip(footprint, lip_height, lip_clearance, wt = wt);
                    _o_channels();
                }
                // vslot + lip: shell and lip are unioned on their own first. In one flat union with the card holder
                // the exported mesh is the same solid, but OpenSCAD's own STL import (used by the checks) lost
                // material along the shell/lip seam at some heights; this grouping re-imports cleanly. The lip gets a
                // drop channel for the card through its ledge (back face = the wall plane): over the card's span the
                // ledge is open, and the upper bin rests on the rest of the ledge.
                if (stacking_lip && anyv) union() {
                    polyhedron(shell[0], shell[1], convexity = 2);
                    difference() {
                        stacking_lip(footprint, lip_height, lip_clearance, wt = wt);
                        for (w = WV) _nvslot_box(_pv(w, "angle"), vm(w), [-_pv(w, "vcard").x / 2 - 0.3, -_pv(w, "vT"), _pv(w, "vR") - 2],
                                                 [_pv(w, "vcard").x + 0.6, _pv(w, "vT"), lip_height + 10]);
                        if (len(ol) > 0) _o_channels();
                    }
                }
                // Finger scoops (G-09): a concave fillet between floor and wall on each listed edge, running through
                // both corner chamfers to a round end on each side wall (T135). On a short bin a round end can climb
                // the label wall into the card's space. vslot: the upright holder's body is kept clear of it (the
                // holder is solid there anyway, except its card pocket and window, which must stay open). slot: the
                // frame's pocket and window are (the frame is solid around them). A side wall's round end tops out at
                // height - 2, up to card thickness + 0.1 mm above the pocket floor, and the pocket can span its corner
                // (e.g. a 32 mm card on a 1-unit edge).
                if (len(WSC) > 0 && len(scoops) > 0) difference() {
                    _scoops();
                    for (w = WSC) if (_pv(w, "kind") == "vslot")
                        _nvslot_box(_pv(w, "angle"), vm(w), [-(_pv(w, "vcard").x + 3) / 2 - 0.01, -_pv(w, "vT") - 0.01, _pv(w, "vzp") - 1],
                                    [_pv(w, "vcard").x + 3.02, _pv(w, "vT") + 1.01, _pv(w, "vR") - _pv(w, "vzp") + 2]);
                    else
                        _nbox(_pv(w, "angle"), [-_pv(w, "card").x / 2 - 0.31 + _pv(w, "ax"), _pv(w, "y0") - _pv(w, "lh") - 1.01, height - 1 - _pv(w, "drop") - 0.01],
                              [_pv(w, "card").x + 0.62, _pv(w, "card").y + 1.32, _pv(w, "drop") + 1.02]);
                }
                else _scoops();
                // Part colors for the planner's OFF preview (T161): dividers and divider label holders red; label
                // shelf, slot frame and vslot holder green; label text blue (native.scad). Shell, base, lip and
                // scoops have none. color() wraps each finished part: in the OFF export the outer color() wins,
                // and the faces an uncolored cutter makes would otherwise get a color of their own.
                // Dividers stop at div_top (T27 cap) and, inside the shelf strip, at the shelf's top face.
                color([1, 0, 0]) difference() {
                    dividers(footprint, zone_ratios, div_top, wt = wt, dt = dt, tops2 = tops2);
                    for (w = LS) _nbox(_pv(w, "angle"), [-top * _pv(w, "fp").x, _pv(w, "y0") - _pv(w, "lh"), height - 1 - _pv(w, "drop")],
                                       [2 * top * _pv(w, "fp").x, top * _pv(w, "fp").y, 2 + _pv(w, "drop")]);
                    if (_pv(P, "lab_notch_on")) _nnotches(hc, dl_notch, dt);
                    // vslot: in the holder's span, dividers end at the frame's face from its floor up (merged below).
                    for (w = WV) _nvslot_box(_pv(w, "angle"), vm(w), [-(_pv(w, "vcard").x + 3) / 2, -_pv(w, "vT"), _pv(w, "vzp") - 1],
                                             [_pv(w, "vcard").x + 3, _pv(w, "vT") + 1, card_depth + 10]);
                }
                // Divider label holders (G-12/G-13), clipped to the cavity.
                if (len(hc) + len(hu) > 0) color([1, 0, 0]) intersection() {
                    if (len(hc) == 0) _ncul_holders(hu);
                    else if (len(hu) == 0) _nholders(hc, card_depth, card_thickness);
                    else union() { _nholders(hc, card_depth, card_thickness); _ncul_holders(hu); }
                    let(cav = skin([rect(_cavity_at(footprint, bin_floor, wt), chamfer = 7), rect(_cavity_at(footprint, height, wt), chamfer = 7)],
                                   z = [bin_floor, height], slices = 0))
                        polyhedron(cav[0], cav[1], convexity = 2);
                }
                if (len(ol) > 0) color([1, 0, 0]) intersection() {
                    for (q = ol) rotate(q[0][2]) multmatrix(o_m(q[0]))
                        if (q[1]) divider_cullenect_socket(q[0][4], q[0][3]); else divider_card_holder([q[0][4], card_depth, card_thickness], q[0][3]);
                    polyhedron(in_clip[0], in_clip[1], convexity = 2);
                }
                if (anyv) {
                    for (w = WV) color([0, 1, 0]) intersection() {
                        _nvslot(_pv(w, "angle"), vm(w), _pv(w, "vcard"), _pv(w, "vR"), vslot_bottom_lip);
                        let(clip = skin([rect1, rect2], z = [bin_floor, total_h], slices = 0))
                            polyhedron(clip[0], clip[1], convexity = 2);
                    }
                    for (m = msg_vslot) echo(m);
                }
                if (len(WL) > 0) {
                    // Clip to the outer wall: the shelf top is the full rim width, but 1 mm below the rim the
                    // tapered outer face is already inset (about 0.08 mm per side at 20 mm height).
                    // With a lip, the clip is the cavity grown by wt / 2 per side, as for the dividers and scoops:
                    // the shelf's ends stop inside the wall, so no shelf face lies on the outer face. Clipped at the
                    // outer face, the union left zero-volume fins or flaps there at some sizes (T152).
                    // A record's cuts: boxes [angle, corner, size] that end a shelf at a corner it yields (labels list).
                    for (w = WL) intersection() {
                        let(fp = _pv(w, "fp"), drop = _pv(w, "drop"), lh = _pv(w, "lh"), ts = _pv(w, "spin"))
                        if (len(_pv(w, "cuts")) == 0)
                            _nlabel(_pv(w, "angle"), [[0, top * fp.y / 2, height], [0, 0, -(1 + drop)], [0, -wt, 0]],
                                    _label_shelf_data(fp, lh, wt),
                                    [_pv(w, "show"), _pv(w, "text"), text_size * 0.72, _text3d_m(0.6, text_size * 0.72), is_undef(ts) ? text_spin : ts],
                                    _pv(w, "kind") == "slot", [fp, _pv(w, "y0") - lh, height - 1 - drop, _pv(w, "card"), drop, top],
                                    _pv(w, "ax"), _pv(w, "tx"));
                        else difference() {
                            _nlabel(_pv(w, "angle"), [[0, top * fp.y / 2, height], [0, 0, -(1 + drop)], [0, -wt, 0]],
                                    _label_shelf_data(fp, lh, wt),
                                    [_pv(w, "show"), _pv(w, "text"), text_size * 0.72, _text3d_m(0.6, text_size * 0.72), ts],
                                    _pv(w, "kind") == "slot", [fp, _pv(w, "y0") - lh, height - 1 - drop, _pv(w, "card"), drop, top],
                                    _pv(w, "ax"), _pv(w, "tx"));
                            for (c = _pv(w, "cuts")) _nbox(c[0], c[1], c[2]);
                        }
                        polyhedron(in_clip[0], in_clip[1], convexity = 2);
                    }
                    // A divider parallel to the label edge that lands under the shelf leaves a sliver zone; it is
                    // lowered to 2 mm under the shelf's underside (T179, div_tops).
                    for (m = msg_shelf) echo(m);
                }
                // T246: shelves and card frames on compartment faces (labels list), clipped like the side shelves
                for (r = LF) intersection() {
                    _nface_label(_pv(r, "kind") == "slot", _pv(r, "angle"), _pv(r, "s"), _pv(r, "y0"), _pv(r, "yb"), _pv(r, "lh"),
                                 _pv(r, "z0"), _pv(r, "drop"), _pv(r, "card"), _pv(r, "cx"),
                                 [_pv(r, "show"), _pv(r, "text"), text_size * 0.72, _text3d_m(0.6, text_size * 0.72), 0], _pv(r, "tc"));
                    polyhedron(in_clip[0], in_clip[1], convexity = 2);
                }
            }
            // Half cells are always on +X / +Y (as v1.3); half bins are rotated to fit (G-02).
            base_cutout(footprint, spacing = grid_spacing, groove = 2.25);
            if (magnets) magnet_holes(footprint);
            for (w = WU) _ncullenect(_pv(w, "angle"), _pv(w, "cul_size"), _pv(w, "cul_y"), _pv(w, "cul_z"), height + 0.5, _pv(w, "ax"));
        }
    if (anchor == BOT && spin == 0 && orient == UP && $children == 0) _body();
    else attachable(anchor, spin, orient, size = [top * footprint.x, top * footprint.y, height]) {
        down(height / 2) _body();
        children();
    }
}

module magnet_holes(footprint, spacing = grid_spacing) _nmagnet_holes(footprint, spacing, cyl(h = 2, d1 = 28, d2 = 26, anchor = BOT));



// Stacking (G-10). A bin's bottom (top*fp - 4) is smaller than the rim opening (top*fp - 3), so without help bins
// nest. The ledge (top face at the rim, opening top*fp - 6, 45 deg underside) carries the upper bin's bottom;
// the lip (above the rim, outer face = the rim's outer outline, so the footprint is unchanged) follows the upper
// bin's base chamfer (1.5 mm in over 4 mm) with lip_clearance per side and stops it sliding.
module stacking_lip(footprint, h, c, ledge = 1.5, wt = wall) {
    fp = top * footprint;
    up_bot = fp - [1, 1] * (taper + wall);                   // upper bin's bottom outline
    up_at = function(z) up_bot + [1, 1] * wall * z / bin_floor;   // its width z mm up (rect0 -> rect1 widens by wall)
    in0 = taper * (1 - (height - bin_floor) / (height + h - bin_floor));   // continues the plain-bin taper
    // T137: the ledge's underside runs from 0.1 mm inside the inner wall (wt) to the fixed opening (fp - 6, 3 mm
    // in), from height - ledge - 1.01 - low to height - 0.5. low keeps it no flatter than 45 deg: 0 from wt 1.09 up.
    low = max(0, 1.09 - wt);
    // The outer piece (rect(fp - in0) at the rim -> rect(fp) at the top) starts 1.75 mm below the rim, 0.5 mm inside
    // the outer wall, so it runs through the rim's plane (T152). Standing on the shell's top face, it left the two
    // touching faces unfused: edges on 4 triangles at the outline, or a loose zero-volume sheet.
    tuck = fp - [1, 1] * (in0 + taper * 1.75 / (height + h - bin_floor) + 2 * 0.5);
    _nlip(skin([rect(tuck, chamfer = 7), rect(fp - [1, 1] * in0, chamfer = 7), rect(fp, chamfer = 7)],
               z = [height - 1.75, height, height + h], slices = 0),
          skin([rect(fp - [1, 1] * (wt + 0.5), chamfer = 7), rect(fp - [1, 1] * (wt + 0.5), chamfer = 7)],
               z = [height - ledge - 1, height], slices = 0),
          skin([rect(up_bot + [2, 2] * c, chamfer = 7), rect(up_at(h) + [2, 2] * c, chamfer = 7)],
               z = [height, height + h + 0.01], slices = 0),
          // ledge: open below to the inner wall, opening fp - walls - 2*ledge (fp - 6) at the top at any wt
          skin([rect(fp - [1, 1] * (2 * wt - 0.2), chamfer = 7), rect(fp - [1, 1] * (walls + 2 * ledge), chamfer = 7),
                rect(fp - [1, 1] * (walls + 2 * ledge), chamfer = 7)],
               z = [height - ledge - 1.01 - low, height - 0.5, height + 0.01], slices = 0));
}




// Fillet along the inner wall of edge e (built at +Y, then turned), clipped like the dividers so it
// stays inside the wall at the chamfered corners.
// Scoops of radius r on the edges es, one clip, each corner's chamfer piece once (T166). A corner gets a piece when
// one of its two walls is in es: back/front at y = +/-, left/right at x = -/+.
module scoop_group(footprint, es, r, $fn = 96, wt = wall, others = []) {
    c0 = _cavity_at(footprint, bin_floor, wt);
    c1 = _cavity_at(footprint, bin_floor + r, wt);
    has = function(e) len([for (x = es) if (x == e) x]) > 0;
    // others: [edge, radius] of the scoops in the other radius groups. A corner shared with a larger scoop gets only
    // that scoop's chamfer piece: the larger fillet contains the smaller one, and the two pieces meeting on the floor
    // left zero-area triangles at wall 1.0 (T175).
    bigger = function(e) len([for (o = others) if (o[0] == e && o[1] > r) 1]) > 0;
    corners = [for (sx = [1, -1], sy = [1, -1]) let(ey = sy > 0 ? "back" : "front", ex = sx > 0 ? "right" : "left")
        if ((has(ey) || has(ex)) && !bigger(ey) && !bigger(ex)) [sx, sy]];
    _nscoop_group(c0, [for (e = es) (e == "back" || e == "front") ? c0 : [c0.y, c0.x]], [for (e = es) _edge_angle(e)], r,
                  skin([rect(c0 + [wt, wt], chamfer = 7), rect(c1 + [wt, wt], chamfer = 7)],
                       z = [bin_floor - 0.01, bin_floor + r], slices = 0), wt, bin_floor, corners,
                  // A scoop drops its side-wall lean pieces only when both of its side walls have a scoop in this group
                  // (T171). Dropping only the one next to a scooped side left zero-area floor triangles at wall 1.0 with
                  // three scoops, or with the fourth in another radius group (T175).
                  leans = [for (e = es) let(sd = _side_edges(e)) has(sd[0]) && has(sd[1]) ? [false, false] : [true, true]]);
}

module scoop(footprint, e, r, $fn = 96, wt = wall) {
    c0 = _cavity_at(footprint, bin_floor, wt);
    c1 = _cavity_at(footprint, bin_floor + r, wt);
    fr = (e == "back" || e == "front") ? c0 : [c0.y, c0.x];
    _nscoop(fr, r, _edge_angle(e), skin([rect(c0 + [wt, wt], chamfer = 7), rect(c1 + [wt, wt], chamfer = 7)],
                                       z = [bin_floor - 0.01, bin_floor + r], slices = 0), wt, bin_floor);
}

// tops = [axis, [top per divider along that axis]] (T179: dividers under the label shelf stop lower); others: height_top.
// T246: tops2 = [[top per x divider], [top per y divider]] instead (either axis can have lowered dividers).
module dividers(footprint, zone_ratios, height_top, wt = wall, dt = wall, tops = undef, tops2 = undef) {
    z1 = max(height_top, bin_floor + 1);      // v1.3 errored when divider top was below the floor
    c0 = _cavity_at(footprint, bin_floor, wt);
    c1 = _cavity_at(footprint, z1, wt);
    // Clip to the cavity grown by wt/2 per side, same 7 mm corner chamfer: a divider end that lands in a
    // chamfered corner then stops inside the wall instead of poking through the outer face.
    clip = skin([rect(c0 + [wt, wt], chamfer = 7), rect(c1 + [wt, wt], chamfer = 7)],
                z = [bin_floor, z1], slices = 0);
    // a lowered divider (top under height_top): its own top and cavity there
    low = function(a, k) !is_undef(tops2) ? (tops2[a][k] < height_top ? max(tops2[a][k], bin_floor + 1) : undef)
                         : !is_undef(tops) && tops[0] == a && tops[1][k] < height_top ? max(tops[1][k], bin_floor + 1) : undef;
    xs = _divider_centers(zone_ratios[0], c0.x, dt);
    ys = _divider_centers(zone_ratios[1], c0.y, dt);
    _ndividers([for (k = [0 : 1 : len(xs) - 1]) let(zl = low(0, k), c = is_undef(zl) ? c1 : _cavity_at(footprint, zl, wt))
                   [[xs[k], 0, bin_floor], _prismoid_data([dt, c0.y + wt], [dt, c.y + wt], (is_undef(zl) ? z1 : zl) - bin_floor)]],
               [for (k = [0 : 1 : len(ys) - 1]) let(zl = low(1, k), c = is_undef(zl) ? c1 : _cavity_at(footprint, zl, wt))
                   [[0, ys[k], bin_floor], _prismoid_data([c0.x + wt, dt], [c.x + wt, dt], (is_undef(zl) ? z1 : zl) - bin_floor)]],
               clip);
}



// Printable label card (G-15): card_size plate with raised text kept `inset` from every edge (the holders'
// lips are 1.2 mm + 0.3 mm clearance), so it fits the outer slot (G-11) and the divider holders (G-12).
module label_card(txt, card = [30, 8, 0.5], size = 4, text_h = 0.6, inset = 1.5)
    _nlabel_card(txt, card, size, text_h, inset, _text3d_m(text_h, size));

// Label shelf: BOSL2 prismoid(size1 = [top * footprint.x - 2 * wt - width, .1], size2 = [top * footprint.x, width],
// shift = [0, -width / 2], h = width, chamfer1 = 0, chamfer2 = [7, 7, 0, 0], anchor = TOP + BACK), as data for _nlabel().
function _label_shelf_data(footprint, width, wt = wall) =
    _prismoid_data([top * footprint.x - 2 * wt - width, .1], [top * footprint.x, width], width,
                   shift = [0, -width / 2], chamfer1 = 0, chamfer2 = [7, 7, 0, 0], anchor = TOP + BACK);

// What BOSL2's prismoid() module draws, as data: [VNF anchored BOT, the attachable() matrix for `anchor`, h,
// TOP anchor point]. _nprismoid() / _nlabel() apply them in the module's order (multmatrix, then down(h / 2)).
function _prismoid_data(size1, size2, h, shift = [undef, undef], chamfer1, chamfer2, anchor = BOT) =
    let(d = prismoid(size1 = size1, size2 = size2, h = h, shift = shift, rounding = 0, chamfer = 0,
                     chamfer1 = chamfer1, chamfer2 = chamfer2, anchor = BOT, _return_dim = true),
        geom = attach_geom(size = d[1], size2 = d[2], shift = d[3]))
    [d[0], _attach_transform(anchor, 0, UP, geom), d[1].z, _find_anchor(TOP, geom)[1]];

// text3d(..., h, size, atype = "ycenter", anchor = CENTER + BOT): its anchor matrix.
function _text3d_m(h, size) = _attach_transform([0, 0, -1], 0, UP, attach_geom(size = [size, size, h]));

