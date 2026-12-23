# Sortimo
Designs for bins and accessories to fit Sortimo T-BOXX cases.

Optimized for use with the OpenSCAD Customizer.

## Quick start

Clone this repo (the `lib/` folder must be included), then open a file in OpenSCAD:

| I want to… | Open this file |
|------------|----------------|
| Print a bin | `sortimo_bin_v1.3.scad` *(or standalone `sortimo_bin_v1.2.scad`)* |
| Drug box inserts | `drug-box/` *(see [drug-box/README.md](drug-box/README.md))* |

## Requirements

OpenSCAD-2025.01.06 or later.  Do NOT use the 2021.01 version.   https://openscad.org/downloads#snapshots

The BOSL2 Library for OpenSCAD.  https://github.com/BelfrySCAD/BOSL2

## Credits

The `cullenect` label style and divider label style make sockets for Cullenect click labels by Cullen J Webb
(MIT License), https://github.com/CullenJWebb/Cullenect-Labels. The sockets are built here from Cullenect's published
dimensions; no Cullenect code is included. Make the labels with Cullenect's own tools.

The string and number helpers in `lib/strings.scad` are lean copies of BOSL2 functions (BSD-2-Clause,
https://github.com/BelfrySCAD/BOSL2), so the rules entry runs without BOSL2.

## Layout

- **`sortimo_bin_v*.scad`** — entry files for bin generation (Customizer + render).
- **`sortimo_rules.scad`** — rules only, no geometry and no BOSL2: echoes the bin's messages and `PLAN = [...]`
  (heights, label and divider decisions); `probe_faces = true` also echoes `PROBE = [...]` for every free divider face,
  and `probe_labels = true` echoes `LABEL_PROBES = [...]`: every label place x kind that is not in `labels`, with its
  own verdict. `labels` (both entry files) lists labels of four kinds (shelf, slot, vslot, cullenect) on any outer wall
  or compartment face. The PLAN ends with `base_rings` (the base's ring lines, in cells from the bin's -X / -Y edge)
  and `base_support` (the node line a 0.5-cell side also needs under its half strip), for placing bins on a case floor.
- **`lib/`** — shared dimensions and bin modules (users normally do not edit these).
- **`tests/base_rings_check.py`** — renders `base_cutout` for every footprint and fails if `base_rings` disagrees.
- **`drug-box/`** — paramedic drug box inserts and accessories.

## Change Log

2026/06/06  
    sortimo_bin_v1.0.scad - Initial Design for H63-style bins to fit T-BOXX 320.<br>
    sortimo_bin_v1.1.scad - Lowered the label shelf so raised text never exceeds max bin height.<br>
    sortimo_bin_v1.2.scad - Added support for H95-style bins and half-size bins.<br>

2026/06/07
    sortimo_bin_v1.3.scad - Extracted shared bin code into lib/; removed half-unit mirroring; proportional divider zones (e.g. [1,2]).<br>
    lib/ + drug-box/ - Shared bin dimensions/modules; drug box accessory folder.