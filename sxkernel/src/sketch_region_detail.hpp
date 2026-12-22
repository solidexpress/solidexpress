#pragma once
// Named contour-construction steps used by Sketch::contour_faces_impl.
// Kernel tests call these directly. Not a Godot-facing API.

#include <string>
#include <vector>

#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Ax2.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>

namespace sx {
namespace region_detail {

struct CircPad {
    gp_Pnt c;
    double r = 0.0;
};

struct PntSeg {
    gp_Pnt a, b;
};

// Nest disjoint closed wires: nested → holes, otherwise separate solids.
std::vector<TopoDS_Shape> nest_solid_contours(const gp_Pln& pln,
                                              const std::vector<TopoDS_Face>& simple_faces,
                                              const std::vector<TopoDS_Wire>& wires,
                                              std::string* err);

// Planar split of a padded face by every sketch edge (shared-arc sketches).
std::vector<TopoDS_Shape> contours_by_planar_split(const gp_Pln& pln, const gp_Ax2& ax,
                                                   const std::vector<TopoDS_Edge>& edges,
                                                   std::string* err);

// Rebuild concentric polygon holes (AF hexes) that nest never saw as wires.
std::vector<TopoDS_Wire> recover_concentric_polygon_holes(
    const gp_Ax2& ax, const std::vector<CircPad>& circs, const std::vector<PntSeg>& segs);

// Named rules (D7). Defaults match SketchRegionRules / existing walks.
std::vector<TopoDS_Shape> drop_faces_smaller_than(std::vector<TopoDS_Shape> faces,
                                                  double min_mm2,
                                                  std::vector<std::string>* report);

}  // namespace region_detail
}  // namespace sx
