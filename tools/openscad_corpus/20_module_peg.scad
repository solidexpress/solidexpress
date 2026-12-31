
module peg(s=5) { cube([s,s,s]); }
for (i = [0:2]) translate([i*8, 0, 0]) peg(4);
