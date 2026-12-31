
union() {
  cube([10, 4, 6]);
  mirror([1, 0, 0]) cube([10, 4, 6]);
  scale([1, 1, 0.5]) translate([0, 6, 0]) cube([10, 4, 6]);
}
