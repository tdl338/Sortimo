// Sortimo bin rules (T216): every decision the generator makes before it builds geometry, with no BOSL2, so the
// planner can ask the generator itself (sortimo_rules.scad: about 15 ms of parsing instead of about 200 with BOSL2).
// sortimo_bin.scad builds from the same plan, so the two cannot drift.
include <dimensions.scad>
include <strings.scad>
include <divider_layout.scad>

// T218: the limits a planner checks its form fields against, read once per generator (sortimo_limits(), echoed as
// LIMITS by sortimo_rules.scad). The checks below read the same values, so the two cannot drift.
sortimo_wall_range = [1, 2.5];          // wall_thickness, mm
sortimo_divider_range = [0.8, 2.5];     // divider_thickness, mm
sortimo_card_depth_margin = 1.3;        // a slot card d mm deep needs label_height >= d + this (pocket 0.3 + 1 mm)
sortimo_edges = ["back", "front", "left", "right"];
sortimo_opposite = [["back", "front"], ["front", "back"], ["left", "right"], ["right", "left"]];
sortimo_divider_label_styles = ["card", "cullenect"];
function _opposite(e) = sortimo_opposite[search([e], sortimo_opposite)[0]][1];
// label_text_facing: auto (= the opposite side), the opposite side (0: text reads from there) or the label edge (180)
function sortimo_text_spin(label_edge, facing) =
    facing == "auto" || facing == _opposite(label_edge) ? 0
  : facing == label_edge ? 180
  : assert(false, str("label_text_facing must be auto, ", label_edge, " or ", _opposite(label_edge),
                      " for a ", label_edge, " label, got ", facing));
function sortimo_limits() =
    [["wall_thickness", sortimo_wall_range],
     ["divider_thickness", sortimo_divider_range],
     ["card_depth_margin", sortimo_card_depth_margin],
     ["label_edges", sortimo_edges],
     // per label edge, the label_text_facing values it takes
     ["text_facing", [for (e = sortimo_edges) [e, ["auto", _opposite(e), e]]]],
     ["divider_label_styles", sortimo_divider_label_styles]];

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

// ---- Divider label holders (G-12/G-13); the solids are in native.scad ----
function _parse_divider_labels(s) =
    [for (t = _r_split(s, ";")) let(p = [for (q = _r_split(t, ",")) _r_strip(q, " ")])
        if (len(p) == 3) [_r_int(p[0]), _r_int(p[1]), p[2]]
        else if (len(_r_strip(t, " ")) > 0) [undef, undef, t]];

// Validated holders [x, y, angle, top, card length, entry]: each gets the longest card in `lens` (sorted
// longest first) that fits its clear span and clears the finger scoops; WARNING and skip when none fits.
// _divider_holders_all (T216): every entry as [why, holder or undef, entry], why "" = placed; _divider_holders
// echoes the WARNINGs (unless quiet) and returns the placed holders.
// cul (T127): Cullenect sockets instead of card holders; lens are then label widths, and the body is the socket pad
// (1.6 mm off the divider, top 2 mm under the divider top, socket floor 14 mm under that, 1 mm floor, 45 deg underside).
// wall_top (T230): the reference top of a holder on an outer wall, which hangs from the wall and not from the divider
// height; undef = div_top.
function _divider_holders_all(footprint, zr, entries, lens, cd, ct, div_top, label_edge, label_h, scoops, scoop_r, lip_on = false,
                          wt = wall, dt = wall, cul = false, tops = undef, vslot = false, wall_top = undef) =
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
        // T230: a holder on an outer wall hangs from the wall top (wall_top), whatever the divider height.
        // T179: a holder on a lowered divider (tops, as for dividers()) hangs from that divider's top
        dtop = outer && !is_undef(wall_top) ? wall_top
             : is_undef(tops) || !v || outer ? div_top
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
                 label_edge, label_h, scoops, scoop_r, lip_on, true, wt, dt, cul, tops, vslot, wall_top) : [],
        pb = xd && has([i, j, "back"]) ? _divider_holders(footprint, zr, [[i, j, "back"]], lens, cd, ct, div_top,
                 label_edge, label_h, scoops, scoop_r, lip_on, true, wt, dt, cul, tops, vslot, wall_top) : [],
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
            : outer && zbot < bin_floor + 1 ? str("bin too low for a ", cul ? "Cullenect socket" : str(cd, " mm card"), " on the ", f, " wall (needs a ",
                                          bin_floor + 1 + (cul ? 2 + 14 : cd + 0.3) + 1 + T + height - dtop, " mm bin body)")
            : zbot < bin_floor + 1 ? (cul ? str("divider too low for a Cullenect socket (needs a ", bin_floor + 1 + 2 + 14 + 1 + T, " mm divider top)")
                                          : str("divider too low for a ", cd, " mm card (needs a ", bin_floor + 1 + cd + 0.3 + 1 + T, " mm divider top)"))
            : len(span_ok) == 0 ? str("compartment [", i, ", ", j, "] ", f, " side has ", round((hi - lo) * 10) / 10,
                                   " mm clear", partner == "" ? "" : str(" (", yv, " mm left for the", partner, " holder in the same corner)"),
                                   "; the shortest ", cul ? "label" : "card", " (", min(lens), " mm) needs ", min(lens) + 3, " mm", cul ? "; needs a wider compartment" : "")
            : len(fits) == 0 ? str("compartment [", i, ", ", j, "] ", f, " side: a finger scoop rises above the holder's bottom (z ",
                                   round(zbot * 10) / 10, "); ", outer ? "use a taller bin" : "raise the dividers", " or drop the scoop")
            : "",
        mid = why == "" ? at(fits[0] + 3) : 0)
        [why, why == "" ? concat(xd ? [div, mid, ang, dtop, fits[0], e] : [mid, div, ang, dtop, fits[0], e], outer ? [true] : []) : undef, e]
    ];
function _divider_holders(footprint, zr, entries, lens, cd, ct, div_top, label_edge, label_h, scoops, scoop_r, lip_on = false, quiet = false,
                          wt = wall, dt = wall, cul = false, tops = undef, vslot = false, wall_top = undef) =
    [for (r = _divider_holders_all(footprint, zr, entries, lens, cd, ct, div_top, label_edge, label_h, scoops, scoop_r, lip_on,
                                   wt, dt, cul, tops, vslot, wall_top))
        let(w = r[0] == "" || quiet ? 0 : echo(str("WARNING: divider label ", r[2], " skipped: ", r[0])) 0) if (r[0] == "") r[1]];

// T184: the drop channel through the lip ledge over an outer-wall holder: the card + 0.6, a Cullenect label + 0.3
function _holder_channel(len, cul) = cul ? len + 0.3 : len + 0.6;


// The decisions of sortimo_bin (T216): one source for the module and for sortimo_rules.scad (no geometry). Reads
// the globals height, total_height, label, label_height and divider_height as the module does. Returns
// [[name, value], ...]; _pv(plan, name) reads one. messages: the module's echo lines, in its order (msg_*: by where
// it echoes them). dl: per divider label entry, its holder or why it was skipped. probe = true fills "probes": for
// every compartment face that is not an entry, [face, ok, reason, card length] as if it were added to the entries.
function sortimo_bin_plan(footprint, zone_ratios, label_edge = "back", scoops = [], scoop_radius = 15,
                          stacking_lip = false, lip_height = 2.5, label_style = "shelf", card_lengths = [30, 20],
                          card_depth = 8, card_thickness = 0.5, divider_labels = [], wall_thickness = wall,
                          divider_thickness = wall, cullenect_width = 0, divider_label_style = "card", probe = false) =
    let(
        wt = wall_thickness,
        dt = divider_thickness,
        _a1 = assert(wt >= sortimo_wall_range[0] && wt <= sortimo_wall_range[1],
                     str("wall_thickness must be ", sortimo_wall_range[0], " to ", sortimo_wall_range[1], " mm, got ", wt)) 0,
        _a2 = assert(dt >= sortimo_divider_range[0] && dt <= sortimo_divider_range[1],
                     str("divider_thickness must be ", sortimo_divider_range[0], " to ", sortimo_divider_range[1], " mm, got ", dt)) 0,
        edge_angle = label_edge == "back" ? 0 : label_edge == "left" ? 90 : label_edge == "front" ? 180 : label_edge == "right" ? 270
               : assert(false, str("label_edge must be back/front/left/right, got ", label_edge)),
        side = (label_edge == "back" || label_edge == "front") ? 1 : 0,   // axis the shelf is at the end of
        // T27: with a label, dividers stop at the shelf's top face (1 mm under the rim) everywhere.
        div_top = label ? min(height * divider_height / 100, height - 1) : height * divider_height / 100,
        fp_rot = side == 1 ? footprint : [footprint.y, footprint.x],   // footprint in the shelf's frame
        shelf_y0 = top * fp_rot.y / 2 - wt,   // back face of the shelf (its frame)
        // label_style "cullenect" (T127, specs/cullenect-plan.md): a socket for a Cullenect v2 click label (Cullen J Webb,
        // MIT; built here from its published dimensions) cut into the shelf top. The label is 11 x 1.2 mm and w wide; the
        // socket is w + 0.3 by 11.3, 1.2 deep, its floor on a 0.2 mm layer, with 0.2 mm ribs along both long sides from
        // 0.2 to 0.6 above the floor; above that it is open up to the body top (with a lip, the ledge would block the
        // label). Socket back edge: 0.8 mm in from the inner wall face, or with a lip 3.05 mm in from the outer rim (the
        // ledge opening, so the upper bin keeps its rest). Width: cullenect_width, or 0 = the longest standard width
        // (42n - 6) up to the widest the edge takes past its 7 mm corner chamfers; none: WARNING, text shelf.
        lh = shelf_depth(label_style, label_height, stacking_lip, wt),   // shelf depth (cullenect: 14, 15 with a lip)
        want_cul = label && label_style == "cullenect",
        cul_max = floor(top * fp_rot.x - 2 * wt - 12.6),
        cul_n = floor((cul_max + 6) / 42),
        cul_w = cullenect_width > 0 ? cullenect_width : cul_n >= 1 ? 42 * cul_n - 6 : 0,
        cul_need = cullenect_width > 0 ? cullenect_width : 36,   // narrowest label wanted on this edge
        cul_fix_wt = floor((top * fp_rot.x - 12.6 - cul_need) / 2 * 10 + 1e-6) / 10,   // thickest wall that still fits it
        cul = want_cul && cul_w > 0 && cul_w <= cul_max,
        // with a lip, 0.05 short of the ledge opening plane: a socket back face on that plane met the opening's corner
        // chamfers in a T-junction on 1-cell edges (zero-area triangles, T127 proof)
        cul_y = (stacking_lip ? top * fp_rot.y / 2 - 3.05 : shelf_y0 - 0.8) - 11.3 / 2,   // socket center (shelf frame)
        cul_z = floor((height - 2.2) / 0.2 + 1e-6) * 0.2,   // socket floor; keep the 1e-6 (layer rounding)
        // label_style "slot" (G-11): the shelf drops by the card frame's thickness and a frame on top holds a card
        // that slides in from the cavity side. The card is the longest of card_lengths that fits the edge (Q30:
        // 30 and 20 mm); on an edge too short for any (half-cell edges) the label falls back to the text shelf.
        card_max = floor(top * fp_rot.x - 2 * wt - 16),
        lens = _r_reverse(_r_sort(card_lengths)),
        fit_len = [for (l = lens) if (l <= card_max) l],
        want_slot = label && label_style == "slot",
        slot = want_slot && len(fit_len) > 0,
        card = slot ? [fit_len[0], card_depth, card_thickness] : [0, 0, 0],
        drop = slot ? card.z + 0.3 + 0.8 : 0,   // pocket (card + 0.3) + 0.8 mm top frame
        _a3 = assert(!slot || card.y + sortimo_card_depth_margin <= lh, str("card depth ", card.y, " mm needs label_height >= ", card.y + sortimo_card_depth_margin)) 0,
        // label_style "vslot" (T123): the card stands upright against the inside of the label wall, in the divider-label
        // holder (pocket card + 0.3, 0.8 mm plate with a window, open at the top, 45 deg underside; native.scad), tilted
        // so it lies on the wall (the inner face leans outward going up). Card top 0.3 mm and frame top 2 mm under
        // vR = rim - 1. The card is the longest of card_lengths whose pocket clears the 7 mm corner chamfers at the pocket
        // floor; on an edge too short for any, the label falls back to the text shelf (as the slot does).
        // vslot_bottom_lip: 1.2 = frame (lips on the sides and bottom), 0 = rails (side rails only).
        want_vslot = label && label_style == "vslot",
        vcav = function(z) let(c = _cavity_at(footprint, z, wt)) side == 1 ? c : [c.y, c.x],   // cavity in the shelf frame
        vR = height - 1,
        vT = card_thickness + 0.3 + 0.8,   // holder depth off the wall
        vzp = vR - card_depth - 0.3,   // pocket floor
        vmax = vcav(vzp).x - 14 - 0.6,   // straight wall at the pocket floor, less end play
        fit_v = [for (l = lens) if (l <= vmax) l],
        vslot = want_vslot && len(fit_v) > 0,
        vcard = vslot ? [fit_v[0], card_depth, card_thickness] : [0, 0, 0],
        // T179: a divider parallel to the label edge whose back face is past the shelf's inner edge stands under the
        // shelf's 45-degree underside, and with the floor, walls and that underside it closed the zone behind it (a sealed
        // pocket). Such a divider stops 2 mm under the underside where its back face meets it. div_tops: the top of each
        // divider along `side` (div_top for the others).
        lsgn = (label_edge == "back" || label_edge == "right") ? 1 : -1,
        div_tops = [for (d = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor, wt)[side], dt))
                let(b = lsgn * d + dt / 2)
                label && !vslot && b > shelf_y0 - lh ? min(div_top, height - 1 - drop - lh + (shelf_y0 - b) - 2) : div_top],
        // divider_label_style "cullenect" (T127): a Cullenect vertical socket on a pad instead of the card holder, for the
        // longest standard label (42n - 6) that fits, or cullenect_width; no finger notch.
        dcul = divider_label_style == "cullenect",
        _a4 = assert(len([for (x = sortimo_divider_label_styles) if (x == divider_label_style) x]) > 0,
                     str("divider_label_style must be card or cullenect, got ", divider_label_style)) 0,
        kept = is_string(divider_labels) ? _parse_divider_labels(divider_labels) : divider_labels,
        hl_lens = dcul ? (cullenect_width > 0 ? [cullenect_width] : [for (n = [9 : -1 : 1]) 42 * n - 6]) : lens,
        hcall = function(es) _divider_holders_all(footprint, zone_ratios, es,
                               hl_lens,
                               card_depth, card_thickness, div_top, label ? label_edge : "", lh,
                               scoops, scoop_radius, stacking_lip, wt = wt, dt = dt, cul = dcul, tops = [side, div_tops], vslot = vslot,
                               wall_top = label ? height - 1 : height),   // T230: the top of a 100% divider
        hall = hcall(kept),
        holders = [for (r = hall) if (r[0] == "") r[1]],
        // T184: holders on a divider (6 fields) and on an outer wall's inner face (7th field true)
        dholders = [for (h = holders) if (len(h) == 6) h],
        oholders = [for (h = holders) if (len(h) == 7) h],
        scoop_r0 = [for (e = scoops) min(scoop_radius, height - bin_floor - 2 - (label && e == label_edge
                ? (vslot ? card_depth + card_thickness + 3.4 : lh + 1 + drop) : 0))],
        // T178: with scoops on two opposite walls, a radius over half the cavity's span makes the two fillets cross
        // mid-bin (a ridge that other scoops' surfaces then meet: bad mesh). Such a scoop is capped at half the span.
        scoop_c0 = _cavity_at(footprint, bin_floor, wt),
        scoop_span = [for (e = scoops) (e == "back" || e == "front") ? scoop_c0.y : scoop_c0.x],
        scoop_opp = [for (e = scoops) let(o = e == "back" ? "front" : e == "front" ? "back" : e == "left" ? "right" : "left")
                 len([for (j = [0 : 1 : len(scoops) - 1]) if (scoops[j] == o && scoop_r0[j] >= 3) j]) > 0],
        scoop_rs = [for (i = [0 : 1 : len(scoops) - 1]) scoop_opp[i] && 2 * scoop_r0[i] > scoop_span[i]
                ? scoop_span[i] / 2 : scoop_r0[i]],
        // the module's echo lines by where it echoes them; messages = all of them, in its order
        msg_top = concat([for (r = hall) if (r[0] != "") str("WARNING: divider label ", r[2], " skipped: ", r[0])],
                         (label && lh != label_height) ? [str("Label shelf: ", lh, " mm deep for the Cullenect socket (label_height ", label_height, ")")] : [],
                         (want_cul && (cul_w <= 0 || cul_w > cul_max)) ? [str("WARNING: no Cullenect label fits the ", label_edge, " edge (max ", cul_max, " mm",
                 cullenect_width > 0 ? str(", asked ", cullenect_width, " mm") : "", "); using the text shelf; ",
                 cul_fix_wt >= 1 ? str("use wall <= ", cul_fix_wt, " or ") : "", "use a longer edge (more cells)",
                 cullenect_width > 0 ? " or a narrower cullenect_width" : "")] : [],
                         (cul) ? [str("Cullenect label (", label_edge, " edge): ", cul_w, " x 11 mm",
                      (cul_w + 6) % 42 == 0 ? str(" (", (cul_w + 6) / 42, "U)") : "", ", socket floor z ", cul_z, ", center ", cul_y, " from the bin center")] : [],
                         (want_slot && len(fit_len) == 0) ? [str("WARNING: no label card fits the ", label_edge, " edge (max ", card_max, " mm, cards ", lens, "); using the text shelf")] : [],
                         (slot) ? [str("Label card (", label_edge, " edge): ", card.x, " x ", card.y, " x ", card.z, " mm")] : [],
                         (want_vslot && len(fit_v) == 0) ? [str("WARNING: no label card fits the ", label_edge, " edge (max ", floor(vmax), " mm, cards ", lens, "); using the text shelf")] : [],
                         (vslot) ? [str("Label card (", label_edge, " edge): ", vcard.x, " x ", vcard.y, " x ", vcard.z, " mm")] : []),
        msg_channels = [if (stacking_lip) for (h = oholders)
        str("Divider label ", h[5], ": on the outer ", h[5][2], " wall; the lip ledge is cut over the ",
                 dcul ? "label" : "card", " (", _holder_channel(h[4], dcul), " mm) so it drops in")],
        msg_cards = [for (h = holders) dcul ? str("Divider Cullenect label ", h[5], ": ", h[4], " x 11 mm")
                                : str("Divider label card ", h[5], ": ", h[4], " x ", card_depth, " x ", card_thickness, " mm")],
        msg_scoops = concat([for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] < 3) str("WARNING: no room for a scoop on the ", scoops[i], " wall (radius ", scoop_rs[i], " mm)")],
                            [for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] != scoop_r0[i]) str("Scoop on the ", scoops[i], " wall: radius ", scoop_rs[i], " mm (", scoop_r0[i],
                     " capped at half the ", scoop_span[i], " mm cavity: scoops on both opposite walls)")]),
        msg_vslot = !(vslot) ? [] : [let(sgn = (label_edge == "back" || label_edge == "right") ? 1 : -1,
                        ds  = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor, wt)[side], dt))
                    for (d = ds) if (sgn * d + dt / 2 > shelf_y0 - lh)
                        str("WARNING: divider at ", d, " mm stands in front of the ", label_edge, " label card")],
        msg_shelf = !(label && !vslot) ? [] : [let(ds = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor, wt)[side], dt))
                    for (k = [0 : 1 : len(ds) - 1]) if (lsgn * ds[k] + dt / 2 > shelf_y0 - lh)
                        str("WARNING: divider at ", ds[k], " mm sits under the ", label_edge, " label shelf",
                                 div_tops[k] < div_top ? str(": lowered by ", div_top - div_tops[k], " mm to ", div_tops[k],
                                                             " mm, 2 mm under the shelf") : "")],
        messages = concat(msg_top, msg_channels, msg_cards, msg_scoops, msg_vslot, msg_shelf),
        // per entry for the planner: [entry, ok, reason, x, y, angle, top, card length, outer wall, lip channel width]
        dl = [for (r = hall) let(h = r[1]) r[0] == "" ? [r[2], true, "", h[0], h[1], h[2], h[3], h[4], len(h) == 7,
                                                      len(h) == 7 && stacking_lip ? _holder_channel(h[4], dcul) : 0]
                                                   : [r[2], false, r[0]]],
        nzx = probe ? len(_as_ratios(zone_ratios[0])) : 0, nzy = probe ? len(_as_ratios(zone_ratios[1])) : 0,
        probes = !probe ? [] : [for (i = [0 : nzx - 1], j = [0 : nzy - 1], f = ["left", "right", "front", "back"])
                   if (len([for (k = kept) if (k == [i, j, f]) 1]) == 0)
                   let(r = [for (q = hcall(concat(kept, [[i, j, f]]))) if (q[2] == [i, j, f]) q][0])
                   [[i, j, f], r[0] == "", r[0], r[0] == "" ? r[1][4] : 0]])
    [["height", height], ["total_height", total_height],
     ["min_total_height", sortimo_min_total_height(label, label_style, label_height, card_depth, card_thickness, stacking_lip, lip_height, wall_thickness)],
     ["wt", wt],
     ["dt", dt],
     ["edge_angle", edge_angle],
     ["side", side],
     ["div_top", div_top],
     ["fp_rot", fp_rot],
     ["shelf_y0", shelf_y0],
     ["lh", lh],
     ["want_cul", want_cul],
     ["cul_max", cul_max],
     ["cul_n", cul_n],
     ["cul_w", cul_w],
     ["cul_need", cul_need],
     ["cul_fix_wt", cul_fix_wt],
     ["cul", cul],
     ["cul_y", cul_y],
     ["cul_z", cul_z],
     ["card_max", card_max],
     ["lens", lens],
     ["fit_len", fit_len],
     ["want_slot", want_slot],
     ["slot", slot],
     ["card", card],
     ["drop", drop],
     ["want_vslot", want_vslot],
     ["vcav", vcav],
     ["vR", vR],
     ["vT", vT],
     ["vzp", vzp],
     ["vmax", vmax],
     ["fit_v", fit_v],
     ["vslot", vslot],
     ["vcard", vcard],
     ["lsgn", lsgn],
     ["div_tops", div_tops],
     ["dcul", dcul],
     ["kept", kept],
     ["hl_lens", hl_lens],
     ["hcall", hcall],
     ["hall", hall],
     ["holders", holders],
     ["dholders", dholders],
     ["oholders", oholders],
     ["scoop_r0", scoop_r0],
     ["scoop_c0", scoop_c0],
     ["scoop_span", scoop_span],
     ["scoop_opp", scoop_opp],
     ["scoop_rs", scoop_rs],
     ["msg_top", msg_top],
     ["msg_channels", msg_channels],
     ["msg_cards", msg_cards],
     ["msg_scoops", msg_scoops],
     ["msg_vslot", msg_vslot],
     ["msg_shelf", msg_shelf],
     ["messages", messages],
     ["dl", dl],
     ["probes", probes]];

function _pv(plan, name) = plan[search([name], plan)[0]][1];
// the plan without function values (vcav), for echo(PLAN = ...)
function sortimo_plan_echo(plan) = [for (kv = plan) if (!is_function(kv[1])) kv];

// The entry's derived values (T216), shared by sortimo_bin_v1.3.scad and sortimo_rules.scad.
// The least total height (lip included) the options need; the entry raises a lower bin_height/custom_height to it.
function sortimo_min_total_height(label, label_style, label_height, card_depth, card_thickness, stacking_lip, lip_height,
                                  wall_thickness) =
    sortimo_min_height(label, label_style == "vslot" ? max(label_height, card_depth + card_thickness + 2.4) : shelf_depth(label_style, label_height, stacking_lip, wall_thickness), label_style == "slot" ? card_thickness + 1.1 : 0) + (stacking_lip ? lip_height : 0);
function sortimo_total_height(bin_height, custom_height, label, label_style, label_height, card_depth, card_thickness,
                              stacking_lip, lip_height, wall_thickness) =
    sortimo_bin_height(bin_height, custom_height, sortimo_min_total_height(label, label_style, label_height, card_depth,
                                                                           card_thickness, stacking_lip, lip_height, wall_thickness));
function sortimo_scoops(front, back, left, right) = [for (e = [["front", front], ["back", back], ["left", left], ["right", right]]) if (e[1]) e[0]];
