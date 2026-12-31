
r = 6; // [3:1:12]
h = 18; // [8:1:40]
union() {
  cylinder(r=r, h=h);
  translate([0,0,h]) sphere(r=r);
}
