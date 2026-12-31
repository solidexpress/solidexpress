
l = 60; // [40:2:100]
w = 40; // [30:2:80]
h = 20; // [10:1:40]
wall = 2; // [1.2:0.2:4]
difference() {
  cube([l, w, h]);
  translate([wall, wall, wall]) cube([l-2*wall, w-2*wall, h]);
}
