// Proportional divider placement from zone width ratios.
// Accepts a ratio string for Customizer (e.g. "1", "1,2", "1:2", "1,1,1") or a numeric list.

// OpenSCAD has no parseInt(); ord() returns ASCII code (e.g. ord("5") == 53).
// Digits "0"–"9" are ASCII 48–57; subtract 48 to get the numeric value.
function _is_digit(c) = c >= 48 && c <= 57;

function _parse_uint(s, i = 0, acc = 0) =
    (i >= len(s) || !_is_digit(ord(s[i]))) ? acc :
    _parse_uint(s, i + 1, acc * 10 + ord(s[i]) - 48);

function _split_on(s, sep) =
    len(s) == 0 ? [] :
    let(pos = search(sep, s))
    pos == [] ? [s] :
    concat([substr(s, 0, pos[0])], _split_on(substr(s, pos[0] + 1), sep));

function _trimmed_uint(s) = max(1, _parse_uint(s));

// "1,2" / "1:2" / "1, 2" / "1.5:1" → numbers. Spaces ignored; "," and ":" both separate;
// a token that is not a positive number becomes 1 (and is echoed as a warning).
function parse_zone_ratios(s) = len(str_strip(s, " ")) == 0 ? [1] :
    let(toks = [for (t = str_split(str_replace_char(str_strip(s, " "), ":", ","), ",")) str_strip(t, " ")],
        vals = [for (t = toks) let(v = parse_num(t)) is_num(v) && v > 0 ? v : 1],
        bad  = [for (t = toks) let(v = parse_num(t)) if (!(is_num(v) && v > 0)) t])
    len(bad) > 0 ? echo(str("WARNING: zone ratio(s) ", bad, " are not positive numbers; using 1")) vals : vals;

function _as_ratios(spec) = is_string(spec) ? parse_zone_ratios(spec) : spec;

function _sum_list(l, i = 0, acc = 0) =
    i >= len(l) ? acc : _sum_list(l, i + 1, acc + l[i]);

function _prefix_sum(ratios, n) = _sum_list([for (j = [0 : n - 1]) ratios[j]]);

// Cumulative fractions (0–1) from the left edge; n zones → n−1 divider positions.
function divider_positions(spec) =
    let(ratios = _as_ratios(spec))
    len(ratios) < 2 ? [] :
    let(weights = ratios, total = _sum_list(weights))
    [for (i = [1 : len(weights) - 1]) _prefix_sum(weights, i) / total];

// Offset from bin center along an axis; span is base * footprint axis.
function divider_center_offset(fraction, span) = span * (fraction - 0.5);
