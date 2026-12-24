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
     ["divider_label_styles", sortimo_divider_label_styles],
     ["label_kinds", sortimo_label_kinds],
     ["label_codes", sortimo_label_codes]];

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
        mid = why == "" ? at(fits[0] + 3) : 0,
        // T246: the refusal code (sortimo_label_codes) for the labels rows
        code = is_undef(i) || (ok_idx && !v) ? "unreadable" : !ok_idx ? "no_compartment" : outer && f == label_edge ? "face_taken"
             : zbot < bin_floor + 1 ? "too_low" : len(span_ok) == 0 ? "span" : len(fits) == 0 ? "scoop" : "")
        [why, why == "" ? concat(xd ? [div, mid, ang, dtop, fits[0], e] : [mid, div, ang, dtop, fits[0], e], outer ? [true] : []) : undef, e, code]
    ];
function _divider_holders(footprint, zr, entries, lens, cd, ct, div_top, label_edge, label_h, scoops, scoop_r, lip_on = false, quiet = false,
                          wt = wall, dt = wall, cul = false, tops = undef, vslot = false, wall_top = undef) =
    [for (r = _divider_holders_all(footprint, zr, entries, lens, cd, ct, div_top, label_edge, label_h, scoops, scoop_r, lip_on,
                                   wt, dt, cul, tops, vslot, wall_top))
        let(w = r[0] == "" || quiet ? 0 : echo(str("WARNING: divider label ", r[2], " skipped: ", r[0])) 0) if (r[0] == "") r[1]];

// T184: the drop channel through the lip ledge over an outer-wall holder: the card + 0.6, a Cullenect label + 0.3
function _holder_channel(len, cul) = cul ? len + 0.3 : len + 0.6;


// ---- T246: the labels list (A65; spikes/scad/out/t246/design.md D1-D16) ----
// labels: a list or a string. Entry [face, kind, text] = a whole side (face back/front/left/right), [col, row, face, kind,
// text] = one compartment face (col 0 = leftmost, row 0 = front; an outer wall or a divider). String: entries split by
// ";", fields by ","; the text is the rest of the entry after the kind (it may hold commas, not ";").
// Kinds: shelf (text shelf), slot (card frame on a shelf), vslot (upright card holder), cullenect (Cullenect v2 socket:
// in a shelf on a whole side, upright on a compartment face).
sortimo_label_kinds = ["shelf", "slot", "vslot", "cullenect"];
// refusal codes in "labels" rows (scoop and fallback come only from old params)
sortimo_label_codes = ["unreadable", "bad_kind", "no_compartment", "face_taken", "too_low", "span", "depth", "card_depth",
                       "notch", "side_card", "scoop", "fallback"];
function _lab_in(x, l) = len([for (y = l) if (y == x) 1]) > 0;
function _lab_tok(t) =
    let(cs = [for (i = [0 : 1 : len(t) - 1]) if (t[i] == ",") i],
        p = [for (q = _r_split(t, ",")) _r_strip(q, " \t\n\r")],
        txt = function(n) len(cs) >= n ? _r_strip(_r_substr(t, cs[n - 1] + 1), " \t\n\r") : "",
        num = function(s) len(s) > 0 && is_num(_r_int(s)))
    _lab_in(p[0], ["back", "front", "left", "right"]) ? (len(p) >= 2 ? [undef, undef, p[0], p[1], txt(2)] : undef)
  : len(p) >= 4 && num(p[0]) && num(p[1]) ? [_r_int(p[0]), _r_int(p[1]), p[2], p[3], txt(4)] : undef;
function _lab_item(e) =
    is_string(e) ? _lab_tok(e)
  : !is_list(e) ? undef
  : (len(e) == 2 || len(e) == 3) && is_string(e[0]) ? [undef, undef, e[0], e[1], len(e) == 3 && is_string(e[2]) ? e[2] : ""]
  : (len(e) == 4 || len(e) == 5) && is_num(e[0]) && is_num(e[1]) ? [e[0], e[1], e[2], e[3], len(e) == 5 && is_string(e[4]) ? e[4] : ""]
  : undef;
// parsed: [col, row, face, kind, text, entry]; whole side: col = row = undef. entry = the place and kind as read,
// without the text ([face, kind] or [col, row, face, kind]; unreadable: face = undef, entry = as given): what the PLAN
// rows and messages show. Texts stay out of the echoed PLAN: OpenSCAD echoes a quote inside a string as is, and a
// text such as 1/2", 3/4" would end the string early for a reader of the PLAN line.
function _lab_parse(labels) =
    let(raw = is_string(labels) ? [for (t = _r_split(labels, ";")) let(s = _r_strip(t, " \t\n\r")) if (len(s) > 0) s]
            : is_list(labels) ? labels : [])
    [for (r = raw) let(p = _lab_item(r))
        is_undef(p) ? [undef, undef, undef, undef, "", _lab_safe(r)]
                    : concat(p, [_lab_safe(is_undef(p[0]) ? [p[2], p[3]] : [p[0], p[1], p[2], p[3]])])];
// what the user typed, made safe to echo: a " becomes ' (an unreadable entry or a bad kind is shown as given)
function _lab_safe(v) = is_string(v) ? _r_replace_char(v, "\"", "'") : is_list(v) ? [for (x = v) _lab_safe(x)] : v;
// an entry (key) as written in the labels string, for messages: back,slot or 0,1,right,vslot
function _lab_join(l, k = 0) = k >= len(l) ? "" : str(k > 0 ? "," : "", l[k], _lab_join(l, k + 1));
function _lab_ename(e) = is_list(e) ? _lab_join(e) : str(e);
function _lab_rot(a, p) = a == 0 ? p : a == 90 ? [-p.y, p.x] : a == 180 ? [-p.x, -p.y] : [p.y, -p.x];
// the min total height (lip included) a whole-side label of kind k needs: today's rule for that label_style
function _lab_min_th(k, cd, ct, lip, lip_height, wt) =
    sortimo_min_total_height(true, k, label_height, cd, ct, lip, lip_height, wt);

// One whole side e, kind k. yl / yh: what a placed back/front label takes at the -x / +x end of the shelf frame
// (left/right sides only, D11; 0 = nothing): fits shrink by what passes today's corner margin, the card / socket /
// text moves to the middle of what is left (ax, tx), and the shelf ends at that plane (cuts).
// [code, reason, record (the module's keys), depth a left/right label yields here, min total height, size]
function _lab_side(footprint, e, k, text, yl, yh, cd, ct, lens, cw, lip, lip_height, wt, facing) =
    let(side = (e == "back" || e == "front") ? 1 : 0, fp = side == 1 ? footprint : [footprint.y, footprint.x],
        angle = _edge_angle(e), lh = shelf_depth(k, label_height, lip, wt), y0 = top * fp.y / 2 - wt,
        mth = _lab_min_th(k, cd, ct, lip, lip_height, wt),
        es = [max(0, yl - 7), max(0, yh - 7)],
        card_max = floor(top * fp.x - 2 * wt - 16 - es[0] - es[1]),
        fit_len = [for (l = lens) if (l <= card_max) l],
        ec = [max(0, yl - 5.3), max(0, yh - 5.3)],
        cul_max = floor(top * fp.x - 2 * wt - 12.6 - ec[0] - ec[1]), cul_n = floor((cul_max + 6) / 42),
        cul_w = cw > 0 ? cw : cul_n >= 1 ? 42 * cul_n - 6 : 0,
        vcav = function(z) let(c = _cavity_at(footprint, z, wt)) side == 1 ? c : [c.y, c.x],
        vR = height - 1, vT = ct + 0.3 + 0.8, vzp = vR - cd - 0.3,
        ev = [max(0, yl - 5.8), max(0, yh - 5.8)],
        vmax = vcav(vzp).x - 14 - 0.6 - ev[0] - ev[1],
        fit_v = [for (l = lens) if (l <= vmax) l],
        code = total_height < mth - 1e-9 ? "too_low"
             : k == "slot" ? (cd + sortimo_card_depth_margin > lh ? "card_depth" : len(fit_len) == 0 ? "side_card" : "")
             : k == "vslot" ? (len(fit_v) == 0 ? "side_card" : "")
             : k == "cullenect" ? (cul_w <= 0 || cul_w > cul_max ? "side_card" : "") : "",
        reason = code == "too_low" ? str("bin too low for a ", k, " label on the ", e, " side (needs ", mth, " mm total)")
               : code == "card_depth" ? str("card depth ", cd, " mm needs label_height >= ", cd + sortimo_card_depth_margin)
               : code == "side_card" ? (k == "cullenect" ? str("no Cullenect label fits the ", e, " side (max ", cul_max, " mm",
                                                                cw > 0 ? str(", asked ", cw, " mm") : "", ")")
                                        : str("no label card fits the ", e, " side (max ", k == "vslot" ? floor(vmax) : card_max,
                                              " mm, cards ", lens, ")")) : "",
        slot = code == "" && k == "slot", vslot = code == "" && k == "vslot", cul = code == "" && k == "cullenect",
        card = slot ? [fit_len[0], cd, ct] : [0, 0, 0],
        drop = slot ? ct + 0.3 + 0.8 : 0,
        vcard = vslot ? [fit_v[0], cd, ct] : [0, 0, 0],
        ax = slot ? (es[0] - es[1]) / 2 : cul ? (ec[0] - ec[1]) / 2 : vslot ? (ev[0] - ev[1]) / 2 : 0,
        tx = (yl - yh) / 2,
        // the facing applies where it suits this side, else auto (D13)
        spin = facing == e ? 180 : 0,
        big = top * max(footprint.x, footprint.y),
        cuts = vslot ? [] : concat(yl > 0 ? [[angle, [-big, -big, 0], [big - (top * fp.x / 2 - wt - yl), 2 * big, height + 10]]] : [],
                                   yh > 0 ? [[angle, [top * fp.x / 2 - wt - yh, -big, 0], [big, 2 * big, height + 10]]] : []),
        rec = [["kind", k], ["edge", e], ["angle", angle], ["fp", fp], ["y0", y0], ["lh", lh], ["drop", drop], ["card", card],
               ["cul_size", [cul_w + 0.3, 11.3]], ["cul_y", (lip ? top * fp.y / 2 - 3.05 : y0 - 0.8) - 11.3 / 2],
               ["cul_z", floor((height - 2.2) / 0.2 + 1e-6) * 0.2], ["vcard", vcard], ["vR", vR], ["vT", vT], ["vzp", vzp],
               ["vy", vcav(vR).y], ["text", text], ["show", k == "shelf"], ["spin", spin], ["ax", ax], ["tx", tx], ["cuts", cuts],
               ["cul_w", cul_w]],
        size = slot ? card.x : vslot ? vcard.x : cul ? cul_w : top * fp.x - 2 * wt - yl - yh,
        c = _lab_rot(angle, [k == "shelf" ? tx : ax, y0]))
    [code, reason, rec, k == "vslot" ? 0.15 + ct + 0.2 : lh + 0.2, mth, code == "" ? size : 0, c,
     k == "vslot" ? vR : height - 1 - drop, top * fp.x - 2 * wt - yl - yh];

// A compartment face: [left/right face, outer wall, face plane (global x or y at the floor), span a0..a1 along it (floor),
// end a0 / a1 on an outer wall, compartment depth across the face, divider axis (0 = x dividers), divider index, the
// face behind it ([col, row, face] or undef)]
function _lab_face_geo(i, j, f, c0, dx, dy, nx, ny, dt) =
    let(xd = f == "left" || f == "right",
        outer = f == "left" ? i == 0 : f == "right" ? i == nx - 1 : f == "front" ? j == 0 : j == ny - 1,
        xl = i == 0 ? -c0.x / 2 : dx[i - 1] + dt / 2, xh = i == nx - 1 ? c0.x / 2 : dx[i] - dt / 2,
        yl = j == 0 ? -c0.y / 2 : dy[j - 1] + dt / 2, yh = j == ny - 1 ? c0.y / 2 : dy[j] - dt / 2)
    [xd, outer, f == "right" ? xh : f == "left" ? xl : f == "back" ? yh : yl, xd ? yl : xl, xd ? yh : xh,
     xd ? j == 0 : i == 0, xd ? j == ny - 1 : i == nx - 1, xd ? xh - xl : yh - yl, xd ? 0 : 1,
     f == "right" ? i : f == "left" ? i - 1 : f == "back" ? j : j - 1,
     outer ? undef : f == "right" ? [i + 1, j, "left"] : f == "left" ? [i - 1, j, "right"] : f == "back" ? [i, j + 1, "front"] : [i, j - 1, "back"]];

// What a label on the face takes off it (D11 corner partner; D12 opposite face): vslot 0.15 + ct + 0.2 (its card),
// cullenect 1.6 + 0.2 (pad), shelf/slot its depth + 0.2.
function _lab_take(k, lh, ct) = k == "vslot" ? 0.15 + ct + 0.2 : k == "cullenect" ? 1.8 : lh + 0.2;

// One compartment-face entry n against the placed whole sides WP ([q, side result]) and placed faces FP ([q, face
// result]); opp = what the requested label on the opposite face takes (D12). [code, reason, place, kind, take, holder,
// face record, [x, y, angle, top, size, outer, channel, clear], scoop box [bx, by, bottom z]]
function _lab_face(n, footprint, WP, FP, opp, c0, dx, dy, nx, ny, wt, dt, cd, ct, lens, cul_lens, lip, div_top, tops2) =
    let(i = n[0], j = n[1], f = n[2], k = n[3], g = _lab_face_geo(i, j, f, c0, dx, dy, nx, ny, dt),
        xd = g[0], outer = g[1], div = g[2], vert = k == "vslot" || k == "cullenect", cul = k == "cullenect",
        T = cul ? 1.6 : ct + 0.3 + 0.8, lh = label_height, drop = k == "slot" ? ct + 0.3 + 0.8 : 0,
        // D6: outer walls rim - 1; D10 lowered dividers. A shelf / slot on a divider sits 1 mm under its top, as one on an
        // outer wall sits under the rim (flush, its top would be near-coplanar with the divider's: slivers)
        dtop0 = outer ? height - 1 : min(div_top, tops2[g[8]][g[9]]),
        dtop = vert || outer ? dtop0 : dtop0 - 1,
        zbot = vert ? (cul ? dtop - 2 - 14 - 1.0 - T : dtop - cd - 0.3 - 1.0 - T) : dtop - drop - lh,
        cz = _cavity_at(footprint, max(bin_floor, zbot), wt), cza = xd ? cz.y : cz.x,
        ledge_w = 3 - wt, ledge_lo = max(0, 1.09 - wt),
        m = 0.2 + (lip ? max(0, min(ledge_w, (dtop - 2 - (height - 2.5 - ledge_lo)) * (ledge_w / (2 + ledge_lo))) - 1.2) : 0),
        mo = outer ? 7.3 : m,
        lo0 = g[5] ? -cza / 2 + mo : g[3], hi0 = g[6] ? cza / 2 - mo : g[4],
        // placed whole sides across this face's ends: holders yield their strip (as today), shelves and slots + 0.2
        sy = vert ? 0 : 0.2,
        wl = function(e) [for (r = WP) if (_pv(r[1][2], "edge") == e) _pv(r[1][2], "lh")],
        s0 = let(w = wl(xd ? "front" : "left")) len(w) == 0 ? undef : -(top * (xd ? footprint.y : footprint.x) / 2 - wt - w[0]) + sy,
        s1 = let(w = wl(xd ? "back" : "right")) len(w) == 0 ? undef : top * (xd ? footprint.y : footprint.x) / 2 - wt - w[0] - sy,
        lo1 = is_undef(s0) ? lo0 : max(lo0, s0), hi1 = is_undef(s1) ? hi0 : min(hi0, s1),
        // the left/right label in a compartment corner yields to a placed back/front one (D11)
        pt = function(ff) [for (r = FP) if (r[1][2] == [i, j, ff]) r[1][4]],
        p0 = xd ? pt("front") : [], p1 = xd ? pt("back") : [],
        lo = lo1 + (len(p0) > 0 ? p0[0] : 0), hi = hi1 - (len(p1) > 0 ? p1[0] : 0),
        cmid = (g[3] + g[4]) / 2,
        at = function(L) min(max(cmid, lo + L / 2), hi - L / 2),
        fits = k == "shelf" ? [] : [for (l = cul ? cul_lens : lens) if (hi - lo >= l + 3) l],
        behind = is_undef(g[10]) ? [] : [for (r = FP) if (r[1][2] == g[10] && r[1][3] == "vslot") 1],
        place = str("compartment [", i, ", ", j, "] ", f, " side"),
        code = vert ? (zbot < bin_floor + 1 ? "too_low" : len(fits) == 0 ? "span" : "")
             : dtop < bin_floor + 5 + lh + drop ? "too_low"
             : k == "slot" && cd + sortimo_card_depth_margin > lh ? "card_depth"
             : g[7] < lh + 5 + opp ? "depth"
             : len(behind) > 0 ? "notch"
             : (k == "shelf" ? hi - lo < 10 : len(fits) == 0) ? "span" : "",
        reason = code == "too_low" ? (vert ? str(outer ? "bin" : "divider", " too low for a ", cul ? "Cullenect socket" : str(cd, " mm card"),
                                                 " on the ", place, " (needs a ", bin_floor + 1 + (cul ? 2 + 14 : cd + 0.3) + 1 + T + (outer ? 1 : 0),
                                                 outer ? " mm bin body)" : " mm divider top)")
                                           : outer ? str("bin too low for a ", lh, " mm ", k, " on the ", place, " (needs a ",
                                                         bin_floor + 6 + lh + drop, " mm bin body)")
                                                   : str("divider top ", dtop0, " mm is too low for a ", lh, " mm ", k, " on the ", place,
                                                         " (needs ", bin_floor + 6 + lh + drop, " mm)"))
               : code == "card_depth" ? str("card depth ", cd, " mm needs label_height >= ", cd + sortimo_card_depth_margin)
               : code == "depth" ? str(place, ": the compartment is ", round(g[7] * 10) / 10, " mm deep; a ", lh, " mm ", k, " needs ",
                                       lh + 5 + opp, " mm", opp > 0 ? " (with the label on the opposite face)" : "")
               : code == "notch" ? str(place, ": the divider's other side has a card holder (finger notch) on compartment [",
                                       g[10][0], ", ", g[10][1], "] ", g[10][2], " side")
               : code == "span" ? str(place, " has ", round((hi - lo) * 10) / 10, " mm clear; ",
                                      k == "shelf" ? "a shelf needs 10 mm" : str("the shortest ", cul ? "label" : "card", " (",
                                      min(cul ? cul_lens : lens), " mm) needs ", min(cul ? cul_lens : lens) + 3, " mm")) : "",
        ok = code == "",
        L = ok && k != "shelf" ? fits[0] + 3 : 0,
        mid = ok && k != "shelf" ? at(L) : (lo + hi) / 2,
        ang = f == "back" ? 0 : f == "front" ? 180 : f == "right" ? -90 : 90,
        holder = ok && vert ? concat(xd ? [div, mid, ang, dtop, fits[0], n[5]] : [mid, div, ang, dtop, fits[0], n[5]], outer ? [true] : []) : undef,
        // shelf / slot in the face frame (rotate(_edge_angle(f)): the face at +y, along it x = sg * the global coordinate)
        sg = (f == "back" || f == "left") ? 1 : -1, fy = (f == "back" || f == "right") ? 1 : -1,
        fpf = xd ? [footprint.y, footprint.x] : footprint,
        y0 = outer ? top * fpf.y / 2 - wt : fy * div,
        u0 = !is_undef(s0) || len(p0) > 0 ? lo1 + (len(p0) > 0 ? p0[0] : 0) : g[5] ? -1e3 : g[3] - 0.02,
        u1 = !is_undef(s1) || len(p1) > 0 ? hi1 - (len(p1) > 0 ? p1[0] : 0) : g[6] ? 1e3 : g[4] + 0.02,
        face = ok && !vert ? [["kind", k], ["angle", _edge_angle(f)], ["s", [min(sg * u0, sg * u1), max(sg * u0, sg * u1)]],
                              ["y0", y0], ["yb", outer ? y0 + wt : y0 + 0.01], ["lh", lh], ["z0", dtop - drop], ["drop", drop],
                              ["card", k == "slot" ? [fits[0], cd, ct] : [0, 0, 0]], ["cx", sg * mid], ["text", n[4]],
                              ["show", k == "shelf"], ["tc", sg * mid]] : undef,
        dep = vert ? T : lh,
        bu = vert ? [mid - L / 2, mid + L / 2] : [max(g[3], u0), min(g[4], u1)],
        bn = f == "right" || f == "back" ? [div - dep, div] : [div, div + dep],
        cxy = xd ? [div, mid] : [mid, div])
    [code, reason, [i, j, f], k, _lab_take(k, lh, ct), holder, face,
     ok ? [cxy.x, cxy.y, _edge_angle(f), vert ? dtop : dtop - drop, k == "shelf" ? hi - lo : fits[0], outer,
           outer && lip && vert ? _holder_channel(fits[0], cul) : 0, hi - lo]
        : [0, 0, _edge_angle(f), vert ? dtop : dtop - drop, 0, outer, 0, hi - lo],
     ok ? (xd ? [bn, bu, zbot] : [bu, bn, zbot]) : undef];

// The least total height the whole-side entries need (compartment labels never raise it): for the entries'
// total_height before the plan (sortimo_total_height_labels). The bin entry calls it before lib/rules.scad's constants
// are set (sortimo_edges, sortimo_label_kinds), so it and _lab_tok spell the lists out.
// nxy = [compartments along x, along y] (_lab_nz): a whole side after a compartment face on its wall is refused (T279)
// and does not count; undef = every whole-side entry counts (as before T279).
function _lab_min_total(N, cd, ct, lip, lip_height, wt, nxy = undef) =
    let(c1 = is_undef(nxy) ? undef : _lab_code1(N, nxy[0], nxy[1]))
    max([sortimo_min_total_height(false, "shelf", label_height, cd, ct, lip, lip_height, wt),
         for (q = [0 : 1 : len(N) - 1]) let(n = N[q])
             if (is_undef(n[0]) && _lab_in(n[2], ["back", "front", "left", "right"])
                 && _lab_in(n[3], ["shelf", "slot", "vslot", "cullenect"])
                 && (is_undef(nxy) || is_undef(_lab_face_before(N, c1, n[2], q, nxy[0], nxy[1]))))
                 _lab_min_th(n[3], cd, ct, lip, lip_height, wt)]);

// T279 pre-checks shared by the engine and _lab_min_total (lists spelled out, as above). Compartments per axis from a
// zone_ratios spec (as _divider_centers: fewer than 2 zones = 1).
function _lab_nz(zr) = max(1, len(_as_ratios(zr)));
// on an outer wall: compartment entry n = [col, row, face, ...] in an nx x ny grid
function _lab_outer(n, nx, ny) = n[2] == "left" ? n[0] == 0 : n[2] == "right" ? n[0] == nx - 1 : n[2] == "front" ? n[1] == 0 : n[1] == ny - 1;
// per entry "" or the pre-check code: unreadable, bad_kind, no_compartment
function _lab_code1(N, nx, ny) =
    [for (n = N) is_undef(n[2]) || !_lab_in(n[2], ["back", "front", "left", "right"]) ? "unreadable"
               : !_lab_in(n[3], ["shelf", "slot", "vslot", "cullenect"]) ? "bad_kind"
               : !is_undef(n[0]) && !(n[0] == floor(n[0]) && n[1] == floor(n[1]) && n[0] >= 0 && n[0] < nx && n[1] >= 0 && n[1] < ny)
                 ? "no_compartment" : ""];
// Q87 one label per face, the earlier entry keeps it (T279): the first entry before position pos that passed the
// pre-checks and is a compartment face on the outer wall f, or undef. A whole side at pos on f is refused if there is one.
function _lab_face_before(N, c1, f, pos, nx, ny) =
    let(r = [for (p = [0 : 1 : pos - 1]) if (c1[p] == "" && !is_undef(N[p][0]) && N[p][2] == f && _lab_outer(N[p], nx, ny)) p])
    len(r) > 0 ? r[0] : undef;

// The labels list (new mode): what sortimo_bin_plan returns in place of the old label keys, as [[name, value], ...].
// Order: pre-checks, whole sides (back/front, then left/right: corner yield), compartment faces in four phases (back/front
// holders, back/front shelves and slots, left/right holders, left/right shelves and slots), then scoops (D7), rows.
function _lab_engine(footprint, zone_ratios, N, scoops, scoop_radius, lip, lip_height, card_lengths, cd, ct, wt, dt, cw,
                     facing, probe_labels, div_top0) =
    let(c0 = _cavity_at(footprint, bin_floor, wt),
        dx = _divider_centers(zone_ratios[0], c0.x, dt), dy = _divider_centers(zone_ratios[1], c0.y, dt),
        nx = len(dx) + 1, ny = len(dy) + 1, nn = len(N),
        lens = _r_reverse(_r_sort(card_lengths)),
        cul_lens = cw > 0 ? [cw] : [for (n = [9 : -1 : 1]) 42 * n - 6],
        ws = function(n) is_undef(n[0]) && !is_undef(n[2]),
        place = function(n) ws(n) ? [n[2]] : [n[0], n[1], n[2]],
        isouter = function(i, j, f) f == "left" ? i == 0 : f == "right" ? i == nx - 1 : f == "front" ? j == 0 : j == ny - 1,
        vert = function(k) k == "vslot" || k == "cullenect",
        code1 = _lab_code1(N, nx, ny),
        // Q87 one label per face; on an outer wall a whole side and its compartment faces share the faces, and the
        // earlier entry keeps them (T279): fb(f, pos) = the earlier compartment face on wall f, wb(f, pos) = an earlier
        // whole side on f that is not itself refused for one
        fb = function(f, pos) _lab_face_before(N, code1, f, pos, nx, ny),
        wtk = [for (q = [0 : 1 : nn - 1]) code1[q] == "" && ws(N[q]) ? fb(N[q][2], q) : undef],
        wcand = [for (q = [0 : 1 : nn - 1]) if (code1[q] == "" && ws(N[q]) && is_undef(wtk[q])) [q, N[q][2]]],
        wb = function(f, pos) len([for (w = wcand) if (w[1] == f && w[0] < pos) 1]) > 0,
        dup = function(q) len([for (p = [0 : 1 : q - 1]) if (code1[p] == "" && place(N[p]) == place(N[q])) 1]) > 0,
        code2 = [for (q = [0 : 1 : nn - 1]) let(n = N[q])
                    code1[q] != "" ? code1[q]
                  : dup(q) || !is_undef(wtk[q]) || (!ws(n) && isouter(n[0], n[1], n[2]) && wb(n[2], q)) ? "face_taken" : ""],
        wreason = function(p, f) str("compartment [", N[p][0], ", ", N[p][1], "] already has a label on the ", f, " wall (one per face)"),
        reason1 = function(q) let(n = N[q], c = code2[q])
            c == "unreadable" ? str("can't read ", _lab_ename(n[5]), " (use face,kind[,text] or col,row,face,kind[,text])")
          : c == "bad_kind" ? str("kind must be shelf, slot, vslot or cullenect, got ", _lab_safe(n[3]))
          : c == "no_compartment" ? str("no compartment [", n[0], ", ", n[1], "] (", nx, " x ", ny, ")")
          : c == "face_taken" ? (dup(q) ? str(ws(n) ? str("the ", n[2], " side") : str("compartment ", place(n)), " already has a label (one per face)")
                               : !is_undef(wtk[q]) ? wreason(wtk[q], n[2])
                               : str("the ", n[2], " wall has a whole-side label"))
          : "",
        // whole sides
        wq = [for (q = [0 : 1 : nn - 1]) if (code2[q] == "" && ws(N[q])) q],
        sd = function(e, k, t, yl, yh) _lab_side(footprint, e, k, t, yl, yh, cd, ct, lens, cw, lip, lip_height, wt, facing),
        Wa = [for (q = wq) if (N[q][2] == "back" || N[q][2] == "front") [q, sd(N[q][2], N[q][3], N[q][4], 0, 0)]],
        ytake = function(e) let(r = [for (x = Wa) if (x[1][0] == "" && N[x[0]][2] == e) x[1][3]]) len(r) == 0 ? 0 : r[0],
        ylh = function(e) e == "left" ? [ytake("front"), ytake("back")] : e == "right" ? [ytake("back"), ytake("front")] : [0, 0],
        Wb = [for (q = wq) if (N[q][2] == "left" || N[q][2] == "right") let(y = ylh(N[q][2])) [q, sd(N[q][2], N[q][3], N[q][4], y[0], y[1])]],
        WR = concat(Wa, Wb),
        WP = [for (r = WR) if (r[1][0] == "") r],
        // D5: dividers stop at rim - 1 with any whole-side label or compartment shelf/slot; T179 per placed side
        cap = len(wq) > 0 || len([for (q = [0 : 1 : nn - 1]) if (code2[q] == "" && !ws(N[q]) && !vert(N[q][3])) 1]) > 0,
        div_top = cap ? min(div_top0, height - 1) : div_top0,
        tops2 = [for (a = [0, 1]) [for (d = a == 0 ? dx : dy)
                    min([div_top, for (r = WP) let(w = r[1][2], e = _pv(w, "edge"))
                        if (_pv(w, "kind") != "vslot" && ((e == "back" || e == "front") ? 1 : 0) == a)
                        let(s = (e == "back" || e == "right") ? 1 : -1, b = s * d + dt / 2, y0 = _pv(w, "y0"), lh = _pv(w, "lh"))
                        b > y0 - lh ? min(div_top, height - 1 - _pv(w, "drop") - lh + (y0 - b) - 2) : div_top])]],
        // compartment faces
        fq = [for (q = [0 : 1 : nn - 1]) if (code2[q] == "" && !ws(N[q])) q],
        oppk = function(n) let(o = _opposite(n[2]), i = n[0], j = n[1],
                               w = [for (q = wq) if (N[q][2] == o) N[q][3]], r = [for (q = fq) if (place(N[q]) == [i, j, o]) N[q][3]])
            isouter(i, j, o) && len(w) > 0 ? (w[0] == "vslot" ? ct + 1.1 : shelf_depth(w[0], label_height, lip, wt))
          : len(r) == 0 ? 0 : r[0] == "cullenect" ? 1.6 : r[0] == "vslot" ? ct + 1.1 : label_height,
        FE = function(n, prev) _lab_face(n, footprint, WP, [for (r = prev) if (r[1][0] == "") r], oppk(n), c0, dx, dy, nx, ny, wt, dt,
                                         cd, ct, lens, cul_lens, lip, div_top, tops2),
        ph = function(bf, v) [for (q = fq) let(f = N[q][2]) if ((f == "back" || f == "front") == bf && vert(N[q][3]) == v) q],
        Fa = [for (q = ph(true, true)) [q, FE(N[q], [])]],
        Fb = [for (q = ph(true, false)) [q, FE(N[q], Fa)]],
        Fab = concat(Fa, Fb),
        Fc = [for (q = ph(false, true)) [q, FE(N[q], Fab)]],
        Fd = [for (q = ph(false, false)) [q, FE(N[q], concat(Fab, Fc))]],
        FR = concat(Fab, Fc, Fd),
        FP = [for (r = FR) if (r[1][0] == "") r],
        hold = [for (r = FP) if (!is_undef(r[1][5])) [r[1][5], r[1][3] == "cullenect"]],
        // D7: a placed label keeps its place; a scoop near it gets smaller (r <= h + k + sqrt(2hk))
        wsc = function(e) let(r = [for (x = WP) if (_pv(x[1][2], "edge") == e) x[1][2]]) len(r) == 0 ? 0
                : _pv(r[0], "kind") == "vslot" ? cd + ct + 3.4 : _pv(r[0], "lh") + 1 + _pv(r[0], "drop"),
        bound = function(b, e) let(h = b[2] - 2 - bin_floor, k = _scoop_box_dist(c0, e, b[0], b[1])) h <= 0 ? k : h + k + sqrt(2 * h * k),
        scoop_r0 = [for (e = scoops) min([scoop_radius, height - bin_floor - 2 - wsc(e), for (r = FP) bound(r[1][8], e)])],
        scoop_span = [for (e = scoops) (e == "back" || e == "front") ? c0.y : c0.x],
        scoop_opp = [for (e = scoops) len([for (j = [0 : 1 : len(scoops) - 1]) if (scoops[j] == _opposite(e) && scoop_r0[j] >= 3) j]) > 0],
        scoop_rs = [for (i = [0 : 1 : len(scoops) - 1]) scoop_opp[i] && 2 * scoop_r0[i] > scoop_span[i] ? scoop_span[i] / 2 : scoop_r0[i]],
        // rows and messages, in entry order
        find = function(q) let(a = [for (r = WR) if (r[0] == q) r[1]], b = [for (r = FR) if (r[0] == q) r[1]])
            len(a) > 0 ? ["w", a[0]] : len(b) > 0 ? ["f", b[0]] : ["p", undef],
        RS = [for (q = [0 : 1 : nn - 1]) find(q)],
        rows = [for (q = [0 : 1 : nn - 1]) let(n = N[q], R = RS[q], k = is_undef(n[3]) ? "" : n[3])
                  R[0] == "p" ? [n[5], false, reason1(q), code2[q], k, 0, 0, 0, 0, 0, false, 0, 0, 0]
                : R[0] == "w" ? let(s = R[1], w = s[2])
                                [n[5], s[0] == "", s[1], s[0], k, s[6].x, s[6].y, _edge_angle(n[2]), s[7], s[5], true,
                                 s[0] == "" && k == "vslot" && lip ? _pv(w, "vcard").x + 0.6 : 0, s[8], s[4]]
                : let(s = R[1], g = s[7]) [n[5], s[0] == "", s[1], s[0], k, g[0], g[1], g[2], g[3], g[4], g[5], g[6], g[7], 0]],
        mth = _lab_min_total(N, cd, ct, lip, lip_height, wt, [nx, ny]),
        msg_top = concat([for (q = [0 : 1 : nn - 1]) if (!rows[q][1]) str("WARNING: label ", _lab_ename(N[q][5]), " refused: ", rows[q][2])],
                         [for (r = WP) let(w = r[1][2], k = _pv(w, "kind")) if (k != "shelf")
                             k == "cullenect" ? str("Cullenect label ", _lab_ename(N[r[0]][5]), ": ", _pv(w, "cul_w"), " x 11 mm, socket floor z ", _pv(w, "cul_z"))
                                              : str("Label card ", _lab_ename(N[r[0]][5]), ": ", k == "slot" ? _pv(w, "card").x : _pv(w, "vcard").x, " x ", cd, " x ", ct, " mm")],
                         [for (r = FP) if (r[1][3] == "slot") str("Label card ", _lab_ename(N[r[0]][5]), ": ", _pv(r[1][6], "card").x, " x ", cd, " x ", ct, " mm")]),
        msg_channels = [if (lip) for (h = hold) if (len(h[0]) == 7)
            str("Divider label ", _lab_ename(h[0][5]), ": on the outer ", h[0][5][2], " wall; the lip ledge is cut over the ",
                h[1] ? "label" : "card", " (", _holder_channel(h[0][4], h[1]), " mm) so it drops in")],
        msg_cards = [for (h = hold) h[1] ? str("Divider Cullenect label ", _lab_ename(h[0][5]), ": ", h[0][4], " x 11 mm")
                                         : str("Divider label card ", _lab_ename(h[0][5]), ": ", h[0][4], " x ", cd, " x ", ct, " mm")],
        msg_scoops = concat([for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] < 3) str("WARNING: no room for a scoop on the ", scoops[i], " wall (radius ", scoop_rs[i], " mm)")],
                            [for (i = [0 : 1 : len(scoops) - 1]) if (scoop_rs[i] != scoop_r0[i]) str("Scoop on the ", scoops[i], " wall: radius ", scoop_rs[i], " mm (", scoop_r0[i],
                             " capped at half the ", scoop_span[i], " mm cavity: scoops on both opposite walls)")]),
        sidx = function(e) (e == "back" || e == "front") ? 1 : 0,
        lsg = function(e) (e == "back" || e == "right") ? 1 : -1,
        msg_vslot = [for (r = WP) let(w = r[1][2], e = _pv(w, "edge")) if (_pv(w, "kind") == "vslot")
                        for (d = sidx(e) == 1 ? dy : dx) if (lsg(e) * d + dt / 2 > _pv(w, "y0") - _pv(w, "lh"))
                            str("WARNING: divider at ", d, " mm stands in front of the ", e, " label card")],
        msg_shelf = [for (r = WP) let(w = r[1][2], e = _pv(w, "edge"), ds = sidx(e) == 1 ? dy : dx) if (_pv(w, "kind") != "vslot")
                        for (k = [0 : 1 : len(ds) - 1]) if (lsg(e) * ds[k] + dt / 2 > _pv(w, "y0") - _pv(w, "lh"))
                            str("WARNING: divider at ", ds[k], " mm sits under the ", e, " label shelf",
                                tops2[sidx(e)][k] < div_top ? str(": lowered by ", div_top - tops2[sidx(e)][k], " mm to ", tops2[sidx(e)][k],
                                                                 " mm, 2 mm under the shelf") : "")],
        // probes (probe_labels): every place x kind that is not an entry, as if it replaced the entry on that place; its
        // own verdict against the placed labels (D14). [entry, ok, reason, code, size, min total height]. T279: the probe
        // stands at the place's entry (the first that passed the pre-checks) or, with none, after the last entry (pos):
        // one label per face against the earlier entries, as for an entry
        pos = function(pl) let(r = [for (q = [0 : 1 : nn - 1]) if (code1[q] == "" && place(N[q]) == pl) q]) len(r) > 0 ? r[0] : nn,
        probes = !probe_labels ? [] : concat(
            [for (e = sortimo_edges, k = sortimo_label_kinds) if (len([for (q = wq) if (N[q][2] == e && N[q][3] == k) 1]) == 0)
                let(t = fb(e, pos([e])))
                !is_undef(t) ? [[e, k], false, wreason(t, e), "face_taken", 0, 0]
              : let(y = ylh(e), s = sd(e, k, "", y[0], y[1])) [[e, k], s[0] == "", s[1], s[0], s[5], s[4]]],
            [for (i = [0 : 1 : nx - 1], j = [0 : 1 : ny - 1], f = sortimo_edges, k = sortimo_label_kinds)
                if (len([for (q = fq) if (place(N[q]) == [i, j, f] && N[q][3] == k) 1]) == 0)
                let(n = [i, j, f, k, "", [i, j, f, k]])
                isouter(i, j, f) && wb(f, pos([i, j, f])) ? [n[5], false, str("the ", f, " wall has a whole-side label"), "face_taken", 0, 0]
              : let(s = _lab_face(n, footprint, WP, [for (r = FP) if (r[1][2] != [i, j, f]) r], oppk(n), c0, dx, dy, nx, ny, wt, dt,
                                  cd, ct, lens, cul_lens, lip, div_top, tops2))
                [n[5], s[0] == "", s[1], s[0], s[7][4], 0]]))
    [["min_total_height", mth], ["div_top", div_top], ["scoop_r0", scoop_r0], ["scoop_rs", scoop_rs],
     ["msg_top", msg_top], ["msg_channels", msg_channels], ["msg_cards", msg_cards], ["msg_scoops", msg_scoops],
     ["msg_vslot", msg_vslot], ["msg_shelf", msg_shelf],
     ["messages", concat(msg_top, msg_channels, msg_cards, msg_scoops, msg_vslot, msg_shelf)],
     ["lab_side", [for (r = WP) r[1][2]]], ["lab_hc", [for (h = hold) if (len(h[0]) == 6 && !h[1]) h[0]]],
     ["lab_hu", [for (h = hold) if (len(h[0]) == 6 && h[1]) h[0]]], ["lab_ol", [for (h = hold) if (len(h[0]) == 7) h]],
     ["lab_notch_on", len([for (h = hold) if (len(h[0]) == 6 && !h[1]) 1]) > 0], ["lab_face", [for (r = FP) if (!is_undef(r[1][6])) r[1][6]]],
     ["div_tops2", tops2], ["labels", rows], ["label_probes", probes]];


// The decisions of sortimo_bin (T216): one source for the module and for sortimo_rules.scad (no geometry). Reads
// the globals height, total_height, label, label_height and divider_height as the module does. Returns
// [[name, value], ...]; _pv(plan, name) reads one. messages: the module's echo lines, in its order (msg_*: by where
// it echoes them). dl: per divider label entry, its holder or why it was skipped. probe = true fills "probes": for
// every compartment face that is not an entry, [face, ok, reason, card length] as if it were added to the entries.
function sortimo_bin_plan(footprint, zone_ratios, label_edge = "back", scoops = [], scoop_radius = 15,
                          stacking_lip = false, lip_height = 2.5, label_style = "shelf", card_lengths = [30, 20],
                          card_depth = 8, card_thickness = 0.5, divider_labels = [], wall_thickness = wall,
                          divider_thickness = wall, cullenect_width = 0, divider_label_style = "card", probe = false,
                          labels = [], label_text_facing = "auto", probe_labels = false) =
    let(
        // T246: a non-empty labels list replaces the old label params (label, label_edge, label_style, label_text,
        // divider_labels, divider_label_style; D3): `lab` stands for the global `label` below, off then.
        N = _lab_parse(labels),
        labels_on = len(N) > 0,
        lab = label && !labels_on,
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
        div_top = lab ? min(height * divider_height / 100, height - 1) : height * divider_height / 100,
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
        want_cul = lab && label_style == "cullenect",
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
        want_slot = lab && label_style == "slot",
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
        want_vslot = lab && label_style == "vslot",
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
                lab && !vslot && b > shelf_y0 - lh ? min(div_top, height - 1 - drop - lh + (shelf_y0 - b) - 2) : div_top],
        // divider_label_style "cullenect" (T127): a Cullenect vertical socket on a pad instead of the card holder, for the
        // longest standard label (42n - 6) that fits, or cullenect_width; no finger notch.
        dcul = divider_label_style == "cullenect",
        _a4 = assert(len([for (x = sortimo_divider_label_styles) if (x == divider_label_style) x]) > 0,
                     str("divider_label_style must be card or cullenect, got ", divider_label_style)) 0,
        kept = labels_on ? [] : is_string(divider_labels) ? _parse_divider_labels(divider_labels) : divider_labels,
        hl_lens = dcul ? (cullenect_width > 0 ? [cullenect_width] : [for (n = [9 : -1 : 1]) 42 * n - 6]) : lens,
        hcall = function(es) _divider_holders_all(footprint, zone_ratios, es,
                               hl_lens,
                               card_depth, card_thickness, div_top, lab ? label_edge : "", lh,
                               scoops, scoop_radius, stacking_lip, wt = wt, dt = dt, cul = dcul, tops = [side, div_tops], vslot = vslot,
                               wall_top = lab ? height - 1 : height),   // T230: the top of a 100% divider
        hall = hcall(kept),
        holders = [for (r = hall) if (r[0] == "") r[1]],
        // T184: holders on a divider (6 fields) and on an outer wall's inner face (7th field true)
        dholders = [for (h = holders) if (len(h) == 6) h],
        oholders = [for (h = holders) if (len(h) == 7) h],
        scoop_r0 = [for (e = scoops) min(scoop_radius, height - bin_floor - 2 - (lab && e == label_edge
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
                         (lab && lh != label_height) ? [str("Label shelf: ", lh, " mm deep for the Cullenect socket (label_height ", label_height, ")")] : [],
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
        msg_shelf = !(lab && !vslot) ? [] : [let(ds = _divider_centers(zone_ratios[side], _cavity_at(footprint, bin_floor, wt)[side], dt))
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
        probes = !probe || labels_on ? [] : [for (i = [0 : nzx - 1], j = [0 : nzy - 1], f = ["left", "right", "front", "back"])
                   if (len([for (k = kept) if (k == [i, j, f]) 1]) == 0)
                   let(r = [for (q = hcall(concat(kept, [[i, j, f]]))) if (q[2] == [i, j, f]) q][0])
                   [[i, j, f], r[0] == "", r[0], r[0] == "" ? r[1][4] : 0]],
        // T246: what the module builds, as lists (the labels list fills the same keys). From the old params here:
        // lab_side = the whole-side labels (one: the edge label), lab_hc / lab_hu = card / Cullenect holders on
        // dividers, lab_ol = [holder, Cullenect?] on outer walls, lab_notch_on = call _nnotches(lab_hc),
        // lab_face = shelves and slots on compartment faces (none from the old params), div_tops2 = [x, y] tops.
        lab_side = !lab ? [] : [[["kind", vslot ? "vslot" : slot ? "slot" : cul ? "cullenect" : "shelf"],
                                  ["edge", label_edge], ["angle", edge_angle], ["fp", fp_rot], ["y0", shelf_y0], ["lh", lh],
                                  ["drop", drop], ["card", card], ["cul_size", [cul_w + 0.3, 11.3]], ["cul_y", cul_y],
                                  ["cul_z", cul_z], ["vcard", vcard], ["vR", vR], ["vT", vT], ["vzp", vzp], ["vy", vcav(vR).y],
                                  ["text", label_text], ["show", !slot && !cul], ["spin", undef], ["ax", 0], ["tx", 0], ["cuts", []]]],
        lab_n_other = len(_divider_centers(zone_ratios[1 - side], _cavity_at(footprint, bin_floor, wt)[1 - side], dt)),
        div_tops2 = side == 1 ? [[for (k = [0 : 1 : lab_n_other - 1]) div_top], div_tops]
                              : [div_tops, [for (k = [0 : 1 : lab_n_other - 1]) div_top]],
        // T246 "labels" rows from the old params (the edge label as built: a fallback to the text shelf has code
        // "fallback"; divider labels as cullenect / vslot entries) and labels_map, the labels list they map to (D3).
        fb = (want_slot && !slot) || (want_vslot && !vslot) || (want_cul && !cul),
        lkind = vslot ? "vslot" : slot ? "slot" : cul ? "cullenect" : "shelf",
        dkind = dcul ? "cullenect" : "vslot",
        dent = function(e) is_undef(e[0]) ? e[2] : [e[0], e[1], e[2], dkind],
        old_min_th = sortimo_min_total_height(lab, label_style, label_height, card_depth, card_thickness, stacking_lip, lip_height, wall_thickness),
        old_rows = concat(!lab ? [] : [let(c = _lab_rot(edge_angle, [0, shelf_y0]))
                              [[label_edge, label_style], true,
                               fb ? str("no ", want_cul ? "Cullenect label" : "label card", " fits the ", label_edge, " edge; built as a text shelf") : "",
                               fb ? "fallback" : "", lkind, c.x, c.y, edge_angle, vslot ? vR : height - 1 - drop,
                               slot ? card.x : vslot ? vcard.x : cul ? cul_w : top * fp_rot.x - 2 * wt, true,
                               vslot && stacking_lip ? vcard.x + 0.6 : 0, top * fp_rot.x - 2 * wt, old_min_th]],
                          [for (r = hall) let(h = r[1])
                              r[0] == "" ? [dent(r[2]), true, "", "", dkind, h[0], h[1], _edge_angle(r[2][2]), h[3], h[4], len(h) == 7,
                                            len(h) == 7 && stacking_lip ? _holder_channel(h[4], dcul) : 0, 0, 0]
                                         : [dent(r[2]), false, r[0], r[3], dkind, 0, 0, 0, 0, 0, false, 0, 0, 0]]),
        labels_map = concat(!lab ? [] : [[label_edge, lkind]], [for (r = hall) dent(r[2])]),   // texts: label_text
        LP = labels_on ? _lab_engine(footprint, zone_ratios, N, scoops, scoop_radius, stacking_lip, lip_height, card_lengths,
                                     card_depth, card_thickness, wt, dt, cullenect_width, label_text_facing, probe_labels, div_top) : undef,
        // probes for an old link: on the list it maps to
        lprobes = labels_on ? _pv(LP, "label_probes")
                : probe_labels ? _pv(_lab_engine(footprint, zone_ratios, _lab_parse(labels_map), scoops, scoop_radius, stacking_lip,
                                                 lip_height, card_lengths, card_depth, card_thickness, wt, dt, cullenect_width,
                                                 label_text_facing, true, height * divider_height / 100), "label_probes") : [],
        ov = function(k, v) labels_on ? _pv(LP, k) : v)
    [["height", height], ["total_height", total_height],
     ["min_total_height", ov("min_total_height", old_min_th)],
     ["wt", wt],
     ["dt", dt],
     ["edge_angle", edge_angle],
     ["side", side],
     ["div_top", ov("div_top", div_top)],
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
     ["hall", [for (r = hall) [r[0], r[1], r[2]]]],
     ["holders", holders],
     ["dholders", dholders],
     ["oholders", oholders],
     ["scoop_r0", ov("scoop_r0", scoop_r0)],
     ["scoop_c0", scoop_c0],
     ["scoop_span", scoop_span],
     ["scoop_opp", scoop_opp],
     ["scoop_rs", ov("scoop_rs", scoop_rs)],
     ["msg_top", ov("msg_top", msg_top)],
     ["msg_channels", ov("msg_channels", msg_channels)],
     ["msg_cards", ov("msg_cards", msg_cards)],
     ["msg_scoops", ov("msg_scoops", msg_scoops)],
     ["msg_vslot", ov("msg_vslot", msg_vslot)],
     ["msg_shelf", ov("msg_shelf", msg_shelf)],
     ["messages", ov("messages", messages)],
     ["dl", dl],
     ["probes", probes],
     ["labels_on", labels_on],
     ["lab_side", ov("lab_side", lab_side)],
     ["lab_hc", ov("lab_hc", dcul ? [] : dholders)],
     ["lab_hu", ov("lab_hu", dcul ? dholders : [])],
     ["lab_ol", ov("lab_ol", [for (h = oholders) [h, dcul]])],
     ["lab_notch_on", ov("lab_notch_on", !dcul)],
     ["lab_face", ov("lab_face", [])],
     ["div_tops2", ov("div_tops2", div_tops2)],
     ["labels", ov("labels", old_rows)],
     ["labels_map", labels_on ? [] : labels_map],
     ["label_probes", lprobes],
     ["base_rings", sortimo_base_rings(footprint)],       // T270: ring lines (cells, built frame; dimensions.scad)
     ["base_support", sortimo_base_support(footprint)]];  // T270: node lines a one-ring axis also needs

function _pv(plan, name) = plan[search([name], plan)[0]][1];
// the plan without function values (vcav), for echo(PLAN = ...)
// T246: and without the module's lab_* records (they hold texts; see _lab_parse); sortimo_plan_echo_all keeps them (tests)
function sortimo_plan_echo(plan) = [for (kv = plan) if (!is_function(kv[1]) && !_is_lab_key(kv[0])) kv];
function sortimo_plan_echo_all(plan) = [for (kv = plan) if (!is_function(kv[1])) kv];
function _is_lab_key(k) = len(k) > 4 && k[0] == "l" && k[1] == "a" && k[2] == "b" && k[3] == "_";

// The entry's derived values (T216), shared by sortimo_bin_v1.3.scad and sortimo_rules.scad.
// The least total height (lip included) the options need; the entry raises a lower bin_height/custom_height to it.
function sortimo_min_total_height(label, label_style, label_height, card_depth, card_thickness, stacking_lip, lip_height,
                                  wall_thickness) =
    sortimo_min_height(label, label_style == "vslot" ? max(label_height, card_depth + card_thickness + 2.4) : shelf_depth(label_style, label_height, stacking_lip, wall_thickness), label_style == "slot" ? card_thickness + 1.1 : 0) + (stacking_lip ? lip_height : 0);
function sortimo_total_height(bin_height, custom_height, label, label_style, label_height, card_depth, card_thickness,
                              stacking_lip, lip_height, wall_thickness) =
    sortimo_bin_height(bin_height, custom_height, sortimo_min_total_height(label, label_style, label_height, card_depth,
                                                                           card_thickness, stacking_lip, lip_height, wall_thickness));
// T246: the total height with a labels list (the whole-side entries' kinds; compartment labels never raise it)
// zone_ratios ([x, y] specs): a whole side refused for an earlier compartment face on its wall does not count (T279)
function sortimo_total_height_labels(bin_height, custom_height, labels, card_depth, card_thickness, stacking_lip, lip_height,
                                     wall_thickness, zone_ratios = undef) =
    sortimo_bin_height(bin_height, custom_height, _lab_min_total(_lab_parse(labels), card_depth, card_thickness, stacking_lip,
                                                                 lip_height, wall_thickness,
                                                                 is_undef(zone_ratios) ? undef : [_lab_nz(zone_ratios[0]), _lab_nz(zone_ratios[1])]));
function sortimo_scoops(front, back, left, right) = [for (e = [["front", front], ["back", back], ["left", left], ["right", right]]) if (e[1]) e[0]];
