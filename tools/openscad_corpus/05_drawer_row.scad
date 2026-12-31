
count = 3; // [1:1:6]
for (i = [0:count-1]) translate([i*22, 0, 0]) difference() {
  cube([20, 30, 12]);
  translate([2, 2, 2]) cube([16, 26, 12]);
}
