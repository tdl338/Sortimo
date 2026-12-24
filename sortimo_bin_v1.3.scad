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

/* [Walls] */
// Outer wall thickness (mm). The outside and the base stay the same; a thicker wall makes the inside smaller.
wall_thickness = 1.5; // [1:0.1:2.5]

/* [Dividers] */
// Relative zone sizes along X (comma or colon separated). Examples: 1 | 1,2 | 1:2 | 1,1,1
zone_ratios_x = "1";
// Relative zone sizes along Y
zone_ratios_y = "1";
// (% of bin height)
divider_height = 100;  //[5:5:100]
// Divider thickness (mm)
divider_thickness = 1.5; // [0.8:0.1:2.5]

/* [Labels] */
label = true;
label_edge = "back"; // [back, front, left, right]
// shelf = printed text on a shelf; slot = a horizontal frame on the shelf that holds a paper or printed card;
// vslot = a vertical frame on the inside of the label wall: the card stands upright, nearly flush with the wall
// cullenect = a socket in the shelf for a Cullenect click label (by Cullen J Webb, MIT); the shelf is at least 14 mm
// deep (15 with a stacking lip)
label_style = "shelf"; // [shelf, slot, vslot, cullenect]
// Cullenect label width (mm); 0 = the longest standard width (42 x n - 6: 36, 78, 120, ...) that fits the edge
cullenect_width = 0; // [0:1:400]
// Label card lengths (mm); each slot gets the longest that fits (Q30: 30 and 20)
card_lengths = [30, 20];
card_depth = 8;        // [6:0.5:10]
card_thickness = 0.5;  // [0.3:0.1:1]
// Divider labels: "col,row,face; ..." (col 0 = leftmost, row 0 = front; face = left/right/front/back divider)
divider_labels = "";
// card = a holder for a printed card; cullenect = a socket for a Cullenect click label (cullenect_width applies)
divider_label_style = "card"; // [card, cullenect]
// Labels list (T246): when not empty it replaces label, label_edge, label_style, label_text, divider_labels and
// divider_label_style. "face,kind[,text]; col,row,face,kind[,text]; ...": face back/front/left/right alone = the whole
// side; with col,row (col 0 = leftmost, row 0 = front) one compartment face, on an outer wall or a divider.
// kind: shelf, slot, vslot or cullenect. One label per face; a label that does not fit is refused (WARNING).
// A whole side and the compartment faces on its wall share the faces: the earlier entry keeps them.
labels = "";

// Side of the bin the reader stands on; auto = opposite the label edge
label_text_facing = "auto"; // [auto, front, back, left, right]
label_height = 10;   //[7:15]
label_text = "";
text_size = 8;     //[3:0.5:15]

/* [Printed label card] */
// bin = the bin; card = a printable label card for the slots
part = "bin"; // [bin, card]
card_text = "Label";
card_length = 30; // [30, 20]
card_text_size = 4; // [2:0.5:6]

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
dl_debug = false;   // echo divider label holder placements (tests)
plan_echo = false;  // echo PLAN = [[name, value], ...]: the decisions from sortimo_bin_plan (lib/rules.scad; T216)
vslot_bottom_lip = 1.2;   // vslot window: 1.2 = frame (side and bottom lips), 0 = rails (side rails only)
footprint = [footprint_x, footprint_y];
total_height = len(_lab_parse(labels)) > 0
    ? sortimo_total_height_labels(bin_height, custom_height, labels, card_depth, card_thickness, stacking_lip, lip_height,
                                  wall_thickness, [zone_ratios_x, zone_ratios_y])
    : sortimo_total_height(bin_height, custom_height, label, label_style, label_height, card_depth, card_thickness,
                           stacking_lip, lip_height, wall_thickness);
// Q31: the stacking lip counts inside the chosen height (body = height - lip_height)
height = stacking_lip ? total_height - lip_height : total_height;
if (stacking_lip) echo(str("Stacking lip: body ", height, " + lip ", lip_height, " = ", total_height, " mm"));
zone_ratios = [zone_ratios_x, zone_ratios_y];

include <lib/sortimo_bin.scad>

if (part == "card") label_card(card_text, [card_length, card_depth, card_thickness], card_text_size);
else sortimo_bin(footprint, zone_ratios, label_edge = label_edge, magnets = magnets, label_text_facing = label_text_facing,
            scoops = sortimo_scoops(scoop_front, scoop_back, scoop_left, scoop_right),
            scoop_radius = scoop_radius, stacking_lip = stacking_lip, lip_height = lip_height,
            label_style = label_style, card_lengths = card_lengths,
            card_depth = card_depth, card_thickness = card_thickness, divider_labels = divider_labels,
            vslot_bottom_lip = vslot_bottom_lip, wall_thickness = wall_thickness, divider_thickness = divider_thickness,
            cullenect_width = cullenect_width, divider_label_style = divider_label_style, labels = labels);
