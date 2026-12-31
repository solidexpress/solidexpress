
include_lid = 1; // [0, 1]
w = 30; // [20:1:60]
cube([w, w, 10]);
if (include_lid) translate([0, 0, 10]) cube([w, w, 2]);
