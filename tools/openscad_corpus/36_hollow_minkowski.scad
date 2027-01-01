// Hollow solid + sphere kernel — F-18 3D offset.
minkowski() {
  difference() {
    cube([18, 14, 8]);
    translate([2, 2, 2]) cube([14, 10, 6]);
  }
  sphere(r = 1);
}
