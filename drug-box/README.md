# Drug box accessories

Paramedic drug box inserts and organizers for Sortimo T-BOXX bins.

## Requirements

Same as the main [Sortimo README](../README.md): OpenSCAD 2025.x and BOSL2.

## Quick start

| I want to… | Open this file |
|------------|----------------|
| Print a bin | [`sortimo_bin_v1.3.scad`](../sortimo_bin_v1.3.scad) |
| Print a vial insert | *(coming soon)* |

Clone the full repo so `lib/` is present. No extra OpenSCAD path configuration is needed.

## For accessory authors

Shared bin dimensions live in [`lib/dimensions.scad`](../lib/dimensions.scad). Bin geometry modules are in [`lib/sortimo_bin.scad`](../lib/sortimo_bin.scad). Accessory files should `include` `dimensions.scad` only (not `sortimo_bin.scad`) to avoid rendering a bin in the export. See `sortimo_bin_v1.3.scad` for the include order.
