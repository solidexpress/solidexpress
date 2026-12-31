// List-comprehension polygon extruded — F-12.
linear_extrude(height = 5)
  polygon([for (i = [0:3]) [i < 2 ? 0 : 12, (i == 1 || i == 2) ? 8 : 0]]);
