// BOSL2-free string and list helpers for lib/rules.scad (T216), so the planner can ask the generator's rules
// without parsing BOSL2. The parsers follow BOSL2's strings.scad expression for expression (parse_num, parse_frac,
// parse_float, parse_int, str_split, str_strip, str_replace_char, substr; BOSL2: https://github.com/BelfrySCAD/BOSL2,
// BSD-2-Clause, Copyright (c) 2017-2019, Revar Desmera), so they return the same numbers; spikes/scad/t216_parity.scad
// checks that on a corpus. _r_sort and _r_reverse are for number lists only.

function _r_substr(s, pos = 0, n = undef) =
    let(e = is_undef(n) ? len(s) : min(len(s), pos + n)) pos >= e ? "" : chr([for (i = [pos : e - 1]) ord(s[i])]);

// str_split(s, sep) with keep_nulls. sep a string: split at every one of its characters. sep a list: split at the
// first sep[0], then the rest at the first sep[1], and so on (len(sep) + 1 pieces), as BOSL2 does.
function _r_split(s, sep) = is_list(sep) ? _r_split_seq(s, sep, 0, [])
    : let(cut = [for (i = [0 : 1 : len(s) - 1]) if (len(search(s[i], sep)) > 0) i], b = concat([-1], cut), e = concat(cut, [len(s)]))
      [for (k = [0 : len(b) - 1]) _r_substr(s, b[k] + 1, e[k] - b[k] - 1)];
function _r_split_seq(s, sep, i, acc) = i == len(sep) ? concat(acc, [s])
    : let(pos = search(sep[i], s), end = pos == [] ? len(s) : pos[0]) _r_split_seq(_r_substr(s, end + 1), sep, i + 1, concat(acc, [_r_substr(s, 0, end)]));

function _r_lead(s, c, i = 0) = i < len(s) && len(search(s[i], c)) > 0 ? _r_lead(s, c, i + 1) : i;
function _r_trail(s, c, i = 0) = i < len(s) && len(search(s[len(s) - 1 - i], c)) > 0 ? _r_trail(s, c, i + 1) : i;
function _r_strip(s, c) = let(a = _r_lead(s, c)) a == len(s) ? "" : _r_substr(s, a, len(s) - a - _r_trail(s, c));

function _r_replace_char(s, a, b) = len(s) == 0 ? "" : chr([for (c = s) ord(c == a ? b : c)]);

function _r_int_rec(s, i) =
    let(d = search(s[i], "0123456789abcdef"), last = d == [] || d[0] >= 10 ? (0 / 0) : d[0])
    i == 0 ? last : _r_int_rec(s, i - 1) * 10 + last;
function _r_int(s) =
    s == undef ? undef
  : len(s) == 0 ? 0
  : s[0] == "-" ? -_r_int_rec(_r_substr(s, 1), len(s) - 2)
  : s[0] == "+" ?  _r_int_rec(_r_substr(s, 1), len(s) - 2)
  : _r_int_rec(s, len(s) - 1);

function _r_float(s) =
    s == undef ? undef
  : len(s) == 0 ? 0
  : (s[1] == "+" || s[1] == "-") ? (0 / 0)
  : s[0] == "-" ? -_r_float(_r_substr(s, 1))
  : s[0] == "+" ?  _r_float(_r_substr(s, 1))
  : let(es = _r_split(s, "eE"))
    len(es) == 2 ? _r_float(es[0]) * pow(10, _r_int(es[1]))
  : let(ds = _r_split(s, ["."]))
    _r_int(ds[0]) + _r_int(ds[1]) / pow(10, len(ds[1]));

function _r_frac(s, mixed = true, signed = true) =
    s == undef ? undef
  : len(s) == 0 ? 0
  : s[0] == " " ? (0 / 0)
  : signed && s[0] == "-" ? -_r_frac(_r_substr(s, 1), mixed, false)
  : signed && s[0] == "+" ?  _r_frac(_r_substr(s, 1), mixed, false)
  : mixed && (len(search(" ", s)) > 0 || len(search("/", s)) == 0) ?
        let(whole = _r_split(s, [" "])) _r_int_rec(whole[0], len(whole[0]) - 1) + _r_frac(whole[1], false, false)
  : let(sp = _r_split(s, "/"))
    len(sp) != 2 ? (0 / 0)
  : let(num = _r_int_rec(sp[0], len(sp[0]) - 1), den = _r_int_rec(sp[1], len(sp[1]) - 1))
    den < 0 ? (0 / 0) : num / den;

function _r_num(s) = s == undef ? undef : let(v = _r_frac(s)) v == v ? v : _r_float(s);

function _r_reverse(l) = len(l) == 0 ? [] : [for (i = [len(l) - 1 : -1 : 0]) l[i]];
function _r_sort(l) = len(l) <= 1 ? l
    : let(p = l[floor(len(l) / 2)]) concat(_r_sort([for (x = l) if (x < p) x]), [for (x = l) if (x == p) x], _r_sort([for (x = l) if (x > p) x]));
