/* 
    Bin Generator for Sortimo T-Boxx 320. 
    Version 1.3
    Copyright © 2026 By Richard A. Milewski
    All Rights Reserved
    Released under the BSD 2-Clause License
    https://opensource.org/license/bsd-2-clause
*/

include <BOSL2/std.scad>
include <lib/dimensions.scad>

/* [Footprint] */
footprint_x = 1;      //[0.5:0.5:8]
footprint_y = 1;      //[0.5:0.5:8]

/* [Height] */
bin_height = 0; // [0:"H63 - 63mm", 1:"H95 - 95mm", 2:"Custom"]
// Used when bin_height is Custom
custom_height = 45; // [15:0.5:150]

/* [Dividers] */
// Relative zone sizes along X (comma or colon separated). Examples: 1 | 1,2 | 1:2 | 1,1,1
zone_ratios_x = "1";
// Relative zone sizes along Y
zone_ratios_y = "1";
// (% of bin height)
divider_height = 100;  //[5:5:100]

/* [Labels] */
label = true;
label_edge = "back"; // [back, front, left, right]
// Side of the bin the reader stands on; auto = opposite the label edge
label_text_facing = "auto"; // [auto, front, back, left, right]
label_height = 10;   //[7:15]
label_text = "";
text_size = 8;     //[3:0.5:15]

/* [Scoops] */
scoop_front = false;
scoop_back = false;
scoop_left = false;
scoop_right = false;
scoop_radius = 15; // [5:1:30]

/* [Stacking] */
stacking_lip = false;
lip_height = 2.5; // [1:0.5:4]

/* [Magnets] */
magnets = true;

/* [Hidden] */
footprint = [footprint_x, footprint_y];
total_height = sortimo_bin_height(bin_height, custom_height, sortimo_min_height(label, label_height) + (stacking_lip ? lip_height : 0));
// Q31: the stacking lip counts inside the chosen height (body = height - lip_height)
height = stacking_lip ? total_height - lip_height : total_height;
if (stacking_lip) echo(str("Stacking lip: body ", height, " + lip ", lip_height, " = ", total_height, " mm"));
zone_ratios = [zone_ratios_x, zone_ratios_y];

include <lib/sortimo_bin.scad>

sortimo_bin(footprint, zone_ratios, label_edge = label_edge, magnets = magnets, label_text_facing = label_text_facing,
            scoops = [for (e = [["front", scoop_front], ["back", scoop_back], ["left", scoop_left], ["right", scoop_right]]) if (e[1]) e[0]],
            scoop_radius = scoop_radius, stacking_lip = stacking_lip, lip_height = lip_height);
