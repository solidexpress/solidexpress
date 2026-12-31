
// Simple L-bracket
w = 40; // [20:2:80]
t = 4; // [2:0.5:8]
union() {
  cube([w, t, 12]);
  cube([t, w, 12]);
}
