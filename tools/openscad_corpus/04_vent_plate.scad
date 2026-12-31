
n = 4; // [2:1:10]
pitch = 8; // [4:1:16]
cube([n*pitch+4, 20, 3]);
for (i = [0:n-1]) translate([2+i*pitch, 8, -1]) cube([4, 4, 5]);
