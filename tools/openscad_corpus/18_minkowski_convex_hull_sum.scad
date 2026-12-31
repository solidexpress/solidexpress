
// convex-on-convex 3D hull of {a+b} vertex pairs (two tetrahedra)
minkowski() {
  polyhedron(points = [[0,0,0],[8,0,0],[0,8,0],[0,0,8]],
             faces = [[0,1,2],[0,1,3],[0,2,3],[1,2,3]]);
  polyhedron(points = [[0,0,0],[3,0,0],[0,3,0],[0,0,3]],
             faces = [[0,1,2],[0,1,3],[0,2,3],[1,2,3]]);
}
