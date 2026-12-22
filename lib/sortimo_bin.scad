// Sortimo T-Boxx bin modules.

include <BOSL2/std.scad>
include <dimensions.scad>
include <divider_layout.scad>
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
                   wall_thickness = wall, divider_thickness = wall, cullenect_width = 0, divider_label_style = "card") {
    // T137: wt = wall thickness. The outer shell and the base never move: the wall grows inward and everything
    // inside follows the cavity. dt = divider thickness. `wall` (1.5) stays where v1.3's fit-tested base
    // geometry uses it: rect0 and the upper bin's base in the stacking lip.
    wt = wall_thickness;
    dt = divider_thickness;
    assert(wt >= 1 && wt <= 2.5, str("wall_thickness must be 1 to 2.5 mm, got ", wt));
    assert(dt >= 0.8 && dt <= 2.5, str("divider_thickness must be 0.8 to 2.5 mm, got ", dt));
    edge_angle = label_edge == "back" ? 0 : label_edge == "left" ? 90 : label_edge == "front" ? 180 : label_edge == "right" ? 270
               : assert(false, str("label_edge must be back/front/left/right, got ", label_edge));
    side = (label_edge == "back" || label_edge == "front") ? 1 : 0;   // axis the shelf is at the end of
    // T27: with a label, dividers stop at the shelf's top face (1 mm under the rim) everywhere.
    div_top = label ? min(height * divider_height / 100, height - 1) : height * divider_height / 100;
    fp_rot = side == 1 ? footprint : [footprint.y, footprint.x];     // footprint in the shelf's frame
    shelf_y0 = top * fp_rot.y / 2 - wt;                              // back face of the shelf (its frame)
    // label_style "cullenect" (T127, specs/cullenect-plan.md): a socket for a Cullenect v2 click label (Cullen J Webb,
    // MIT; built here from its published dimensions) cut into the shelf top. The label is 11 x 1.2 mm and w wide; the
    // socket is w + 0.3 by 11.3, 1.2 deep, its floor on a 0.2 mm layer, with 0.2 mm ribs along both long sides from
    // 0.2 to 0.6 above the floor; above that it is open up to the body top (with a lip, the ledge would block the
    // label). Socket back edge: 0.8 mm in from the inner wall face, or with a lip 3.05 mm in from the outer rim (the
    // ledge opening, so the upper bin keeps its rest). Width: cullenect_width, or 0 = the longest standard width
    // (42n - 6) up to the widest the edge takes past its 7 mm corner chamfers; none: WARNING, text shelf.
    lh = shelf_depth(label_style, label_height, stacking_lip, wt);        // shelf depth (cullenect: 14, 15 with a lip)
    if (label && lh != label_height) echo(str("Label shelf: ", lh, " mm deep for the Cullenect socket (label_height ", label_height, ")"));
    want_cul = label && label_style == "cullenect";
    cul_max = floor(top * fp_rot.x - 2 * wt - 12.6);
    cul_n = floor((cul_max + 6) / 42);
    cul_w = cullenect_width > 0 ? cullenect_width : cul_n >= 1 ? 42 * cul_n - 6 : 0;
    cul_need = cullenect_width > 0 ? cullenect_width : 36;           // narrowest label wanted on this edge
    cul_fix_wt = floor((top * fp_rot.x - 12.6 - cul_need) / 2 * 10 + 1e-6) / 10;   // thickest wall that still fits it
    if (want_cul && (cul_w <= 0 || cul_w > cul_max))
        echo(str("WARNING: no Cullenect label fits the ", label_edge, " edge (max ", cul_max, " mm",
                 cullenect_width > 0 ? str(", asked ", cullenect_width, " mm") : "", "); using the text shelf; ",
                 cul_fix_wt >= 1 ? str("use wall <= ", cul_fix_wt, " or ") : "", "use a longer edge (more cells)",
                 cullenect_width > 0 ? " or a narrower cullenect_width" : ""));
    cul = want_cul && cul_w > 0 && cul_w <= cul_max;
    // with a lip, 0.05 short of the ledge opening plane: a socket back face on that plane met the opening's corner
    // chamfers in a T-junction on 1-cell edges (zero-area triangles, T127 proof)
    cul_y = (stacking_lip ? top * fp_rot.y / 2 - 3.05 : shelf_y0 - 0.8) - 11.3 / 2;   // socket center (shelf frame)
    cul_z = floor((height - 2.2) / 0.2 + 1e-6) * 0.2;                // socket floor; keep the 1e-6 (layer rounding)
    if (cul) echo(str("Cullenect label (", label_edge, " edge): ", cul_w, " x 11 mm",
                      (cul_w + 6) % 42 == 0 ? str(" (", (cul_w + 6) / 42, "U)") : "", ", socket floor z ", cul_z, ", center ", cul_y, " from the bin center"));
    // label_style "slot" (G-11): the shelf drops by the card frame's thickness and a frame on top holds a card
    // that slides in from the cavity side. The card is the longest of card_lengths that fits the edge (Q30:
    // 30 and 20 mm); on an edge too short for any (half-cell edges) the label falls back to the text shelf.
    card_max = floor(top * fp_rot.x - 2 * wt - 16);
    lens = reverse(sort(card_lengths));
    fit_len = [for (l = lens) if (l <= card_max) l];
    want_slot = label && label_style == "slot";
    if (want_slot && len(fit_len) == 0)
        echo(str("WARNING: no label card fits the ", label_edge, " edge (max ", card_max, " mm, cards ", lens, "); using the text shelf"));
    slot = want_slot && len(fit_len) > 0;
    card = slot ? [fit_len[0], card_depth, card_thickness] : [0, 0, 0];
    drop = slot ? card.z + 0.3 + 0.8 : 0;                            // pocket (card + 0.3) + 0.8 mm top frame
    assert(!slot || card.y + 0.3 + 1 <= lh, str("card depth ", card.y, " mm needs label_height >= ", card.y + 1.3));
    if (slot) echo(str("Label card (", label_edge, " edge): ", card.x, " x ", card.y, " x ", card.z, " mm"));
    // label_style "vslot" (T123): the card stands upright against the inside of the label wall, in the divider-label
    // holder (pocket card + 0.3, 0.8 mm plate with a window, open at the top, 45 deg underside; native.scad), tilted
    // so it lies on the wall (the inner face leans outward going up). Card top 0.3 mm and frame top 2 mm under
    // vR = rim - 1. The card is the longest of card_lengths whose pocket clears the 7 mm corner chamfers at the pocket
    // floor; on an edge too short for any, the label falls back to the text shelf (as the slot does).
    // vslot_bottom_lip: 1.2 = frame (lips on the sides and bottom), 0 = rails (side rails only).
    want_vslot = label && label_style == "vslot";
    vcav = function(z) let(c = _cavity_at(footprint, z, wt)) side == 1 ? c : [c.y, c.x];   // cavity in the shelf frame
    vR = height - 1;
    vT = card_thickness + 0.3 + 0.8;                                  // holder depth off the wall
    vzp = vR - card_depth - 0.3;                                      // pocket floor
    vmax = vcav(vzp).x - 14 - 0.6;                                    // straight wall at the pocket floor, less end play
    fit_v = [for (l = lens) if (l <= vmax) l];
    if (want_vslot && len(fit_v) == 0)
        echo(str("WARNING: no label card fits the ", label_edge, " edge (max ", floor(vmax), " mm, cards ", lens, "); using the text shelf"));
    vslot = want_vslot && len(fit_v) > 0;
    vcard = vslot ? [fit_v[0], card_depth, card_thickness] : [0, 0, 0];
    if (vslot) echo(str("Label card (", label_edge, " edge): ", vcard.x, " x ", vcard.y, " x ", vcard.z, " mm"));
    // canonical holder (face y = 0, toward -y) -> tilted onto the wall's inner face, pivot at height vR
    vm = move([0, vcav(vR).y / 2, vR]) * xrot(-atan(taper / 2 / (height - bin_floor))) * move([0, 0, -vR]);
    // T179: a divider parallel to the label edge whose back face is past the shelf's inner edge stands under the
    // shelf's 45-degree underside, and with the floor, walls and that underside it closed the zone behind it (a sealed
    // pocket). Such a divider stops 2 mm under the underside where its back face meets it. div_tops: the top of each
    // divider along `side` (div_top for the others).
    lsgn = (label_edge == "back" || label_edge == "right") ? 1 : -1;
    div_tops = [for (d = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor, wt)[side], dt))
                let(b = lsgn * d + dt / 2)
                label && !vslot && b > shelf_y0 - lh ? min(div_top, height - 1 - drop - lh + (shelf_y0 - b) - 2) : div_top];
    // Divider label holders (G-12/G-13): one per entry [col, row, face]; col 0 = leftmost (-X), row 0 = front (-Y),
    // face = the compartment's left/right/front/back side, which must be a divider. Bad entries: WARNING, skipped.
    dl_notch = 12;                                                      // finger notch in the divider behind the card
    // divider_label_style "cullenect" (T127): a Cullenect vertical socket on a pad instead of the card holder, for the
    // longest standard label (42n - 6) that fits, or cullenect_width; no finger notch.
    dcul = divider_label_style == "cullenect";
    assert(dcul || divider_label_style == "card", str("divider_label_style must be card or cullenect, got ", divider_label_style));
    holders = _divider_holders(footprint, zone_ratios, is_string(divider_labels) ? _parse_divider_labels(divider_labels) : divider_labels,
                               dcul ? (cullenect_width > 0 ? [cullenect_width] : [for (n = [9 : -1 : 1]) 42 * n - 6]) : lens,
                               card_depth, card_thickness, div_top, label ? label_edge : "", lh,
                               scoops, scoop_radius, stacking_lip, wt = wt, dt = dt, cul = dcul, tops = [side, div_tops], vslot = vslot);
    // T184: holders on a divider (6 fields) and on an outer wall's inner face (7th field true)
    dholders = [for (h = holders) if (len(h) == 6) h];
    oholders = [for (h = holders) if (len(h) == 7) h];
    // An outer-wall holder stands in the vslot frame: back face in the wall's inner face, tilted with the wall
    // (it leans outward going up), pivot at the holder's reference top h[3]. along = its center along the wall.
    o_tilt = -atan(taper / 2 / (height - bin_floor));
    o_m = function(h) let(along = h[0] * cos(h[2]) + h[1] * sin(h[2]), c = _cavity_at(footprint, h[3], wt),
                          W = (h[2] == 0 || h[2] == 180) ? c.y : c.x)
                      move([along, W / 2, h[3]]) * xrot(o_tilt) * move([0, 0, -h[3]]);
    // With a lip, the ledge overhangs the holder's open top: a drop channel through the ledge over the card's
    // pocket (as vslot), from the pocket floor up, cavity side of the wall plane only (never the outer face).
    module _o_channels() for (h = oholders) rotate(h[2]) multmatrix(o_m(h))
        translate([-(dcul ? h[4] + 0.3 : h[4] + 0.6) / 2, -(dcul ? 1.6 : card_thickness + 1.1), h[3] - (dcul ? 2 + 14 + 1.5 : card_depth + 0.3) - 0.01])
            _ncube([dcul ? h[4] + 0.3 : h[4] + 0.6, dcul ? 1.6 : card_thickness + 1.1, (dcul ? 2 + 14 + 1.5 : card_depth + 0.3) + lip_height + 10]);
    if (stacking_lip) for (h = oholders)
        echo(str("Divider label ", h[5], ": on the outer ", h[5][2], " wall; the lip ledge is cut over the ",
                 dcul ? "label" : "card", " (", dcul ? h[4] + 0.3 : h[4] + 0.6, " mm) so it drops in"));
    for (h = holders) echo(dcul ? str("Divider Cullenect label ", h[5], ": ", h[4], " x 11 mm")
                                : str("Divider label card ", h[5], ": ", h[4], " x ", card_depth, " x ", card_thickness, " mm"));
    if (dl_debug) for (h = holders) echo(str("DLH ", h));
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
    rect3 = rect([top * footprint.x - 2 * wt, top * footprint.y - 2 * wt], chamfer = 7);
    rect4 = rect([top * footprint.x - taper - 2 * wt, top * footprint.y - taper - 2 * wt], chamfer = 7);
    shell = skin([rect0, rect1, rect2b, rect3, rect4], z = [0, bin_floor, height, height, bin_floor], slices = skin_slices);
    scoop_r0 = [for (e = scoops) min(scoop_radius, height - bin_floor - 2 - (label && e == label_edge
                ? (vslot ? card_depth + card_thickness + 3.4 : lh + 1 + drop) : 0))];
    // T178: with scoops on two opposite walls, a radius over half the cavity's span makes the two fillets cross
    // mid-bin (a ridge that other scoops' surfaces then meet: bad mesh). Such a scoop is capped at half the span.
    scoop_c0 = _cavity_at(footprint, bin_floor, wt);
    scoop_span = [for (e = scoops) (e == "back" || e == "front") ? scoop_c0.y : scoop_c0.x];
    scoop_opp = [for (e = scoops) let(o = e == "back" ? "front" : e == "front" ? "back" : e == "left" ? "right" : "left")
                 len([for (j = [0 : 1 : len(scoops) - 1]) if (scoops[j] == o && scoop_r0[j] >= 3) j]) > 0];
    scoop_rs = [for (i = [0 : 1 : len(scoops) - 1]) scoop_opp[i] && 2 * scoop_r0[i] > scoop_span[i]
                ? scoop_span[i] / 2 : scoop_r0[i]];
    // Scoops of one radius are built together, each corner's chamfer piece once (T166).
    module _scoops() {
        for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] < 3)
            echo(str("WARNING: no room for a scoop on the ", scoops[i], " wall (radius ", scoop_rs[i], " mm)"));
        for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] != scoop_r0[i])
            echo(str("Scoop on the ", scoops[i], " wall: radius ", scoop_rs[i], " mm (", scoop_r0[i],
                     " capped at half the ", scoop_span[i], " mm cavity: scoops on both opposite walls)"));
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
                if (!(stacking_lip && vslot)) polyhedron(shell[0], shell[1], convexity = 2);
                if (stacking_lip && !vslot && len(oholders) == 0) stacking_lip(footprint, lip_height, lip_clearance, wt = wt);
                if (stacking_lip && !vslot && len(oholders) > 0) difference() {
                    stacking_lip(footprint, lip_height, lip_clearance, wt = wt);
                    _o_channels();
                }
                // vslot + lip: shell and lip are unioned on their own first. In one flat union with the card holder
                // the exported mesh is the same solid, but OpenSCAD's own STL import (used by the checks) lost
                // material along the shell/lip seam at some heights; this grouping re-imports cleanly. The lip gets a
                // drop channel for the card through its ledge (back face = the wall plane): over the card's span the
                // ledge is open, and the upper bin rests on the rest of the ledge.
                if (stacking_lip && vslot) union() {
                    polyhedron(shell[0], shell[1], convexity = 2);
                    difference() {
                        stacking_lip(footprint, lip_height, lip_clearance, wt = wt);
                        _nvslot_box(edge_angle, vm, [-vcard.x / 2 - 0.3, -vT, vR - 2], [vcard.x + 0.6, vT, lip_height + 10]);
                        if (len(oholders) > 0) _o_channels();
                    }
                }
                // Finger scoops (G-09): a concave fillet between floor and wall on each listed edge, running through
                // both corner chamfers to a round end on each side wall (T135). On a short bin a round end can climb
                // the label wall into the card's space. vslot: the upright holder's body is kept clear of it (the
                // holder is solid there anyway, except its card pocket and window, which must stay open). slot: the
                // frame's pocket and window are (the frame is solid around them). A side wall's round end tops out at
                // height - 2, up to card thickness + 0.1 mm above the pocket floor, and the pocket can span its corner
                // (e.g. a 32 mm card on a 1-unit edge).
                if (vslot && len(scoops) > 0) difference() {
                    _scoops();
                    _nvslot_box(edge_angle, vm, [-(vcard.x + 3) / 2 - 0.01, -vT - 0.01, vzp - 1], [vcard.x + 3.02, vT + 1.01, vR - vzp + 2]);
                }
                else if (slot && len(scoops) > 0) difference() {
                    _scoops();
                    _nbox(edge_angle, [-card.x / 2 - 0.31, shelf_y0 - lh - 1.01, height - 1 - drop - 0.01], [card.x + 0.62, card.y + 1.32, drop + 1.02]);
                }
                else _scoops();
                // Part colors for the planner's OFF preview (T161): dividers and divider label holders red; label
                // shelf, slot frame and vslot holder green; label text blue (native.scad). Shell, base, lip and
                // scoops have none. color() wraps each finished part: in the OFF export the outer color() wins,
                // and the faces an uncolored cutter makes would otherwise get a color of their own.
                // Dividers stop at div_top (T27 cap) and, inside the shelf strip, at the shelf's top face.
                color([1, 0, 0]) difference() {
                    dividers(footprint, zone_ratios, div_top, wt = wt, dt = dt, tops = [side, div_tops]);
                    if (label) _nbox(edge_angle, [-top * fp_rot.x, shelf_y0 - lh, height - 1 - drop], [2 * top * fp_rot.x, top * fp_rot.y, 2 + drop]);
                    if (!dcul) _nnotches(dholders, dl_notch, dt);
                    // vslot: in the holder's span, dividers end at the frame's face from its floor up (merged below).
                    if (vslot) _nvslot_box(edge_angle, vm, [-(vcard.x + 3) / 2, -vT, vzp - 1], [vcard.x + 3, vT + 1, card_depth + 10]);
                }
                // Divider label holders (G-12/G-13), clipped to the cavity.
                if (len(dholders) > 0) color([1, 0, 0]) intersection() {
                    if (dcul) _ncul_holders(dholders); else _nholders(dholders, card_depth, card_thickness);
                    let(cav = skin([rect(_cavity_at(footprint, bin_floor, wt), chamfer = 7), rect(_cavity_at(footprint, height, wt), chamfer = 7)],
                                   z = [bin_floor, height], slices = 0))
                        polyhedron(cav[0], cav[1], convexity = 2);
                }
                if (len(oholders) > 0) color([1, 0, 0]) intersection() {
                    for (h = oholders) rotate(h[2]) multmatrix(o_m(h))
                        if (dcul) divider_cullenect_socket(h[4], h[3]); else divider_card_holder([h[4], card_depth, card_thickness], h[3]);
                    let(clip = skin([rect(_cavity_at(footprint, bin_floor, wt) + [wt, wt], chamfer = 7),
                                     rect(_cavity_at(footprint, height, wt) + [wt, wt], chamfer = 7)], z = [bin_floor, height], slices = 0))
                        polyhedron(clip[0], clip[1], convexity = 2);
                }
                if (vslot) {
                    color([0, 1, 0]) intersection() {
                        _nvslot(edge_angle, vm, vcard, vR, vslot_bottom_lip);
                        let(clip = skin([rect1, rect2], z = [bin_floor, total_h], slices = 0))
                            polyhedron(clip[0], clip[1], convexity = 2);
                    }
                    let(sgn = (label_edge == "back" || label_edge == "right") ? 1 : -1,
                        ds  = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor, wt)[side], dt))
                    for (d = ds) if (sgn * d + dt / 2 > shelf_y0 - lh)
                        echo(str("WARNING: divider at ", d, " mm stands in front of the ", label_edge, " label card"));
                }
                if (label && !vslot) {
                    // Clip to the outer wall: the shelf top is the full rim width, but 1 mm below the rim the
                    // tapered outer face is already inset (about 0.08 mm per side at 20 mm height).
                    intersection() {
                        _nlabel(edge_angle, [[0, top * fp_rot.y / 2, height], [0, 0, -(1 + drop)], [0, -wt, 0]],
                                _label_shelf_data(fp_rot, lh, wt),
                                [!slot && !cul, label_text, text_size * 0.72, _text3d_m(0.6, text_size * 0.72), text_spin],
                                slot, [fp_rot, shelf_y0 - lh, height - 1 - drop, card, drop, top]);
                        // With a lip, the clip is the cavity grown by wt / 2 per side, as for the dividers and scoops:
                        // the shelf's ends stop inside the wall, so no shelf face lies on the outer face. Clipped at the
                        // outer face, the union left zero-volume fins or flaps there at some sizes (T152).
                        let(clip = true ? skin([rect(_cavity_at(footprint, bin_floor, wt) + [wt, wt], chamfer = 7),
                                                        rect(_cavity_at(footprint, height, wt) + [wt, wt], chamfer = 7)],
                                                       z = [bin_floor, height], slices = 0)
                                                : skin([rect1, rect2], z = [bin_floor, total_h], slices = 0))
                            polyhedron(clip[0], clip[1], convexity = 2);
                    }
                    // A divider parallel to the label edge that lands under the shelf leaves a sliver zone; it is
                    // lowered to 2 mm under the shelf's underside (T179, div_tops).
                    let(ds = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor, wt)[side], dt))
                    for (k = [0 : 1 : len(ds) - 1]) if (lsgn * ds[k] + dt / 2 > shelf_y0 - lh)
                        echo(str("WARNING: divider at ", ds[k], " mm sits under the ", label_edge, " label shelf",
                                 div_tops[k] < div_top ? str(": lowered by ", div_top - div_tops[k], " mm to ", div_tops[k],
                                                             " mm, 2 mm under the shelf") : ""));
                }
            }
            // Half cells are always on +X / +Y (as v1.3); half bins are rotated to fit (G-02).
            base_cutout(footprint, spacing = grid_spacing, groove = 2.25);
            if (magnets) magnet_holes(footprint);
            if (cul) _ncullenect(edge_angle, [cul_w + 0.3, 11.3], cul_y, cul_z, height + 0.5);
        }
    if (anchor == BOT && spin == 0 && orient == UP && $children == 0) _body();
    else attachable(anchor, spin, orient, size = [top * footprint.x, top * footprint.y, height]) {
        down(height / 2) _body();
        children();
    }
}

module magnet_holes(footprint, spacing = grid_spacing) _nmagnet_holes(footprint, spacing, cyl(h = 2, d1 = 28, d2 = 26, anchor = BOT));

// zone_ratios = [x_spec, y_spec] — ratio strings (e.g. "1,2") or numeric lists.
// Dividers are placed and sized against the real cavity (the inner wall tapers outward from
// bin_floor to the rim), so zones have the requested clear widths at the floor and each divider
// overlaps the inner wall by half the wall thickness at every height, never reaching the outer face.
// wt: wall thickness, dt: divider thickness (T137; default wall = 1.5).
function _cavity_at(footprint, z, wt = wall) =
    bin_floor_plan(footprint, wt) + [1, 1] * taper * (z - bin_floor) / (height - bin_floor);

function _divider_centers(ratios_spec, cavity, dt = wall) =
    let(w = [for (r = _as_ratios(ratios_spec)) max(1, r)], n = len(w))
    n < 2 ? [] :
    let(clear = cavity - (n - 1) * dt, total = _sum_list(w))
    [for (i = [1 : n - 1]) -cavity / 2 + clear * _prefix_sum(w, i) / total + (i - 0.5) * dt];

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

function _edge_angle(e) = e == "back" ? 0 : e == "left" ? 90 : e == "front" ? 180 : e == "right" ? 270
    : assert(false, str("edge must be back/front/left/right, got ", e));

// Plan distance from the box [bx, by] to the floor outline that edge w's scoop follows: the flat wall, both 7 mm
// corner chamfers and their ends J on the side walls (T135). The scoop stands at the fillet's height for that
// distance (0 where the box reaches the outline). c0 = cavity size at the floor.
function _scoop_path(c0, w, ch = 7) = let(X = c0.x / 2, Y = c0.y / 2)
    w == "back"  ? [[-X, Y - ch], [-X + ch, Y], [X - ch, Y], [X, Y - ch]]
  : w == "front" ? [[-X, -Y + ch], [-X + ch, -Y], [X - ch, -Y], [X, -Y + ch]]
  : w == "right" ? [[X - ch, -Y], [X, -Y + ch], [X, Y - ch], [X - ch, Y]]
  :                [[-X + ch, -Y], [-X, -Y + ch], [-X, Y - ch], [-X + ch, Y]];
function _pt_seg(p, a, b) = let(d = b - a, t = max(0, min(1, (p - a) * d / (d * d)))) norm(p - a - t * d);
function _pt_box(p, bx, by) = norm([max(0, bx[0] - p.x, p.x - bx[1]), max(0, by[0] - p.y, p.y - by[1])]);
// box to segment: 0 if they meet (no separating axis among x, y and the segment's normal), else the closest
// corner-to-segment or end-to-box distance
function _box_seg(bx, by, a, b) =
    let(cs = [[bx[0], by[0]], [bx[1], by[0]], [bx[1], by[1]], [bx[0], by[1]]],
        n = [b.y - a.y, a.x - b.x], sd = [for (c = cs) (c - a) * n],
        meet = max(a.x, b.x) >= bx[0] && min(a.x, b.x) <= bx[1] && max(a.y, b.y) >= by[0] && min(a.y, b.y) <= by[1]
               && min(sd) <= 0 && max(sd) >= 0)
    meet ? 0 : min(concat([for (c = cs) _pt_seg(c, a, b)], [_pt_box(a, bx, by), _pt_box(b, bx, by)]));
function _scoop_box_dist(c0, w, bx, by) = let(p = _scoop_path(c0, w)) min([for (i = [0 : 2]) _box_seg(bx, by, p[i], p[i + 1])]);

// The walls on the local +x (mirror 0) and -x (mirror 1) side of a scoop on edge e, after rotate(_edge_angle(e)) (T171).
function _side_edges(e) = e == "back" ? ["right", "left"] : e == "front" ? ["left", "right"]
                        : e == "left" ? ["back", "front"] : ["front", "back"];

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
module dividers(footprint, zone_ratios, height_top, wt = wall, dt = wall, tops = undef) {
    z1 = max(height_top, bin_floor + 1);      // v1.3 errored when divider top was below the floor
    c0 = _cavity_at(footprint, bin_floor, wt);
    c1 = _cavity_at(footprint, z1, wt);
    // Clip to the cavity grown by wt/2 per side, same 7 mm corner chamfer: a divider end that lands in a
    // chamfered corner then stops inside the wall instead of poking through the outer face.
    clip = skin([rect(c0 + [wt, wt], chamfer = 7), rect(c1 + [wt, wt], chamfer = 7)],
                z = [bin_floor, z1], slices = 0);
    // a lowered divider (top under height_top): its own top and cavity there
    low = function(a, k) !is_undef(tops) && tops[0] == a && tops[1][k] < height_top ? max(tops[1][k], bin_floor + 1) : undef;
    xs = _divider_centers(zone_ratios[0], c0.x, dt);
    ys = _divider_centers(zone_ratios[1], c0.y, dt);
    _ndividers([for (k = [0 : 1 : len(xs) - 1]) let(zl = low(0, k), c = is_undef(zl) ? c1 : _cavity_at(footprint, zl, wt))
                   [[xs[k], 0, bin_floor], _prismoid_data([dt, c0.y + wt], [dt, c.y + wt], (is_undef(zl) ? z1 : zl) - bin_floor)]],
               [for (k = [0 : 1 : len(ys) - 1]) let(zl = low(1, k), c = is_undef(zl) ? c1 : _cavity_at(footprint, zl, wt))
                   [[0, ys[k], bin_floor], _prismoid_data([c0.x + wt, dt], [c.x + wt, dt], (is_undef(zl) ? z1 : zl) - bin_floor)]],
               clip);
}

// ---- Divider label holders (G-12/G-13); the solids are in native.scad ----
function _parse_divider_labels(s) =
    [for (t = str_split(s, ";")) let(p = [for (q = str_split(t, ",")) str_strip(q, " ")])
        if (len(p) == 3) [parse_int(p[0]), parse_int(p[1]), p[2]]
        else if (len(str_strip(t, " ")) > 0) [undef, undef, t]];

// Validated holders [x, y, angle, div_top, card length, entry]: each gets the longest card in `lens` (sorted
// longest first) that fits its clear span and clears the finger scoops; WARNING and skip when none fits.
// cul (T127): Cullenect sockets instead of card holders; lens are then label widths, and the body is the socket pad
// (1.6 mm off the divider, top 2 mm under the divider top, socket floor 14 mm under that, 1 mm floor, 45 deg underside).
function _divider_holders(footprint, zr, entries, lens, cd, ct, div_top, label_edge, label_h, scoops, scoop_r, lip_on = false, quiet = false,
                          wt = wall, dt = wall, cul = false, tops = undef, vslot = false) =
    let(c0 = _cavity_at(footprint, bin_floor, wt),
        dx = _divider_centers(zr[0], c0.x, dt), dy = _divider_centers(zr[1], c0.y, dt),
        nx = len(dx) + 1, ny = len(dy) + 1,
        T = cul ? 1.6 : ct + 0.3 + 0.8,
        zbot = cul ? div_top - 2 - 14 - 1.0 - T : div_top - cd - 0.3 - 1.0 - T,   // lowest point (bottom of the 45 deg chamfer)
        cz = _cavity_at(footprint, max(bin_floor, zbot), wt),          // the cavity widens upward, so this is the tightest
        // end margin at an outer wall: 0.2 mm, plus however far the lip's ledge reaches past the holder's 1.2 mm solid
        // end wall into the pocket at the holder's top. The ledge stands ledge_w = 3 - wt past the inner wall at
        // height - 0.5 and starts at height - 2.5 - ledge_lo (stacking_lip's low): a straight line through both,
        // on or outside the ledge's real underside (equal at wt 1.5: 1.5 mm, 0.75 per mm).
        ledge_w = 3 - wt, ledge_lo = max(0, 1.09 - wt),
        m = 0.2 + (lip_on ? max(0, min(ledge_w, (div_top - 2 - (height - 2.5 - ledge_lo)) * (ledge_w / (2 + ledge_lo))) - 1.2) : 0),
        strip_x = top * footprint.x / 2 - wt - label_h, strip_y = top * footprint.y / 2 - wt - label_h)
    [for (e = entries) let(
        i = e[0], j = e[1], f = e[2],
        ok_idx = is_num(i) && is_num(j) && i >= 0 && i < nx && j >= 0 && j < ny,
        xd = ok_idx && (f == "left" || f == "right"),
        div0 = !ok_idx ? undef : f == "right" ? (i < nx - 1 ? dx[i] - dt / 2 : undef) : f == "left" ? (i > 0 ? dx[i - 1] + dt / 2 : undef)
            : f == "back" ? (j < ny - 1 ? dy[j] - dt / 2 : undef) : f == "front" ? (j > 0 ? dy[j - 1] + dt / 2 : undef) : undef,
        // T184: a face on an outer wall takes the same holder on the wall's inner face (div = that face at the floor)
        outer = ok_idx && is_undef(div0) && (f == "left" ? i == 0 : f == "right" ? i == nx - 1 : f == "front" ? j == 0 : f == "back" ? j == ny - 1 : false),
        div = outer ? (f == "right" ? c0.x / 2 : f == "left" ? -c0.x / 2 : f == "back" ? c0.y / 2 : -c0.y / 2) : div0,
        v = !is_undef(div),
        // T179: a holder on a lowered divider (tops, as for dividers()) hangs from that divider's top
        dtop = is_undef(tops) || !v || outer ? div_top
             : let(a = xd ? 0 : 1, k = f == "right" ? i : f == "left" ? i - 1 : f == "back" ? j : j - 1)
               a == tops[0] && tops[1][k] < div_top ? tops[1][k] : div_top,
        zbot = cul ? dtop - 2 - 14 - 1.0 - T : dtop - cd - 0.3 - 1.0 - T,
        cz = _cavity_at(footprint, max(bin_floor, zbot), wt),
        m = 0.2 + (lip_on ? max(0, min(ledge_w, (dtop - 2 - (height - 2.5 - ledge_lo)) * (ledge_w / (2 + ledge_lo))) - 1.2) : 0),
        // clear span along the divider: crossing dividers, outer walls (margin m), and the label strip
        mo = outer ? 7.3 : m,
        lo0 = !v ? 0 : xd ? (j == 0 ? -cz.y / 2 + mo : dy[j - 1] + dt / 2) : (i == 0 ? -cz.x / 2 + mo : dx[i - 1] + dt / 2),
        hi0 = !v ? 0 : xd ? (j == ny - 1 ? cz.y / 2 - mo : dy[j] - dt / 2) : (i == nx - 1 ? cz.x / 2 - mo : dx[i] - dt / 2),
        lo1 = max(lo0, xd ? (label_edge == "front" ? -strip_y : -1e9) : (label_edge == "left" ? -strip_x : -1e9)),
        hi1 = min(hi0, xd ? (label_edge == "back" ? strip_y : 1e9) : (label_edge == "right" ? strip_x : 1e9)),
        // Two holders in one compartment corner: the left/right one yields at the crossing divider, so its body ends
        // 0.2 mm short of the back/front holder's card (0.15 .. 0.15 + ct off that face). Only a placed partner counts.
        yv = cul ? T + 0.2 : 0.15 + ct + 0.2,
        has = function(q) len([for (k = entries) if (k == q) 1]) > 0,
        pf = xd && has([i, j, "front"]) ? _divider_holders(footprint, zr, [[i, j, "front"]], lens, cd, ct, div_top,
                 label_edge, label_h, scoops, scoop_r, lip_on, true, wt, dt, cul, tops, vslot) : [],
        pb = xd && has([i, j, "back"]) ? _divider_holders(footprint, zr, [[i, j, "back"]], lens, cd, ct, div_top,
                 label_edge, label_h, scoops, scoop_r, lip_on, true, wt, dt, cul, tops, vslot) : [],
        lo = lo1 + (len(pf) > 0 ? yv : 0), hi = hi1 - (len(pb) > 0 ? yv : 0),
        partner = len(pf) > 0 ? " front" : len(pb) > 0 ? " back" : "",
        // T189: centered on the compartment (its span at the floor, as the planner draws it) and moved only as far as
        // the clear span [lo, hi] needs: by the lip margin, the label strip, the corner partner.
        cmid = !v ? 0 : xd ? ((j == 0 ? -c0.y / 2 : dy[j - 1] + dt / 2) + (j == ny - 1 ? c0.y / 2 : dy[j] - dt / 2)) / 2
                           : ((i == 0 ? -c0.x / 2 : dx[i - 1] + dt / 2) + (i == nx - 1 ? c0.x / 2 : dx[i] - dt / 2)) / 2,
        at = function(L) min(max(cmid, lo + L / 2), hi - L / 2),
        ang = f == "back" ? 0 : f == "front" ? 180 : f == "right" ? -90 : 90,
        span_ok = !v ? [] : [for (l = lens) if (hi - lo >= l + 3) l],
        fits = !v ? [] : [for (l = lens) let(
                   L = l + 3,
                   mid = at(L),
                   bx = xd ? (f == "right" ? [div - T, div] : [div, div + T]) : [mid - L / 2, mid + L / 2],
                   by = xd ? [mid - L / 2, mid + L / 2] : (f == "back" ? [div - T, div] : [div, div + T]),
                   dist = [for (w = scoops) _scoop_box_dist(c0, w, bx, by)],
                   sc_top = max([0, for (k = dist) k < scoop_r ? bin_floor + scoop_r - sqrt(scoop_r * scoop_r - (scoop_r - max(0, k)) ^ 2) : 0]))
               if (hi - lo >= L && sc_top <= zbot) l],
        why = is_undef(i) ? str("can't read \"", f, "\" (use col,row,face)")
            : !ok_idx ? str("no compartment [", i, ", ", j, "] (", nx, " x ", ny, ")")
            : !v ? str("compartment [", i, ", ", j, "] has no divider on its ", f, " side")
            : outer && f == label_edge ? (vslot ? str("the ", f, " wall holds the label card")
                                                : str("the ", f, " wall has the label shelf (no room for a holder under it)"))
            : zbot < bin_floor + 1 ? (cul ? str("divider too low for a Cullenect socket (needs a ", bin_floor + 1 + 2 + 14 + 1 + T, " mm divider top)")
                                          : str("divider too low for a ", cd, " mm card (needs a ", bin_floor + 1 + cd + 0.3 + 1 + T, " mm divider top)"))
            : len(span_ok) == 0 ? str("compartment [", i, ", ", j, "] ", f, " side has ", round((hi - lo) * 10) / 10,
                                   " mm clear", partner == "" ? "" : str(" (", yv, " mm left for the", partner, " holder in the same corner)"),
                                   "; the shortest ", cul ? "label" : "card", " (", min(lens), " mm) needs ", min(lens) + 3, " mm", cul ? "; needs a wider compartment" : "")
            : len(fits) == 0 ? str("compartment [", i, ", ", j, "] ", f, " side: a finger scoop rises above the holder's bottom (z ",
                                   round(zbot * 10) / 10, "); raise the dividers or drop the scoop")
            : "",
        warned = why == "" ? 0 : quiet ? 1 : echo(str("WARNING: divider label ", e, " skipped: ", why)) 1,
        mid = warned == 0 ? at(fits[0] + 3) : 0)
        if (warned == 0) concat(xd ? [div, mid, ang, dtop, fits[0], e] : [mid, div, ang, dtop, fits[0], e], outer ? [true] : [])
    ];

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

