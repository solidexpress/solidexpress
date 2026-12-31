
// intentionally unlowered diagnostic
minkowski() {
  difference() {
    cube([20, 20, 20], center = true);
    cube([12, 12, 24], center = true);
  }
  polyhedron(points=[[0,0,0],[5,0,0],[0,5,0],[1,1,6]],
             faces=[[0,1,2],[0,1,3],[0,2,3],[1,2,3]]);
}
