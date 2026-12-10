#pragma once
// Pure 2D sketch geometry tools (fillet, offset, trim, extend, pattern).
// No OCCT dependency.

#include <string>
#include <vector>

#include "sx/sketch.hpp"

namespace sx::sketch_tools {

// Trim two lines that share a corner and insert a tangent fillet arc.
// Returns the new arc entity id, or "" on failure.
std::string fillet_corner(Sketch& s, const std::string& line_a_id,
                          const std::string& line_b_id, double radius);

// Offset each entity by signed distance (OFFSETTERS table by entity type).
// Lines: a parallel copy (positive = left of direction) with driving Distance
// on both ends. Circles: Concentric plus a driving Distance Δr (copy.r −
// source.r); Diameter on the copy is non-driving. Arcs: same with non-driving
// Radius. Elliptical arcs: a sampled spline along the left normal of the
// CCW tangent (offset of an ellipse is not an ellipse). Copies of a connected
// source chain get Coincident at shared corners so a later solve cannot slide
// the parallels apart. Distance ≈ 0, or a circle/arc with r + d ≤ 0, is
// refused (empty result, sketch unchanged for that entity).
// Returns new entity ids in input order (omitting skips / refusals).
std::vector<std::string> offset_entities(Sketch& s,
                                         const std::vector<std::string>& entity_ids,
                                         double distance);

// Trim the portion of a line, circle, or ellipse nearest to (px, py), bounded
// by its intersections with other non-construction lines/circles/arcs/ellipses.
//
// LINE: intersections at parameter t in (0,1), including arc/ellipse endpoints
// that lie on the segment. End-segment trim shortens the existing line;
// interior trim removes it and adds two shorter lines. When a moved end
// meets a curve (circle/arc/ellipse), that endpoint drops Symmetric /
// Coincident / PointOnLine and gains Coincident(point, cutter).
// CIRCLE: with >= 2 intersections, replaces the circle with an ARC spanning
// the remaining (untrimmed) portion via Sketch::add_arc.
// ELLIPSE: with >= 2 intersections, replaces the ellipse with an ELLIPTICAL
// ARC spanning the remaining portion via Sketch::add_elliptical_arc.
// Point-on-curve (Self), centre, and minor-axis constraints are remapped
// onto the new arc so a later solve cannot drop a coincident that already
// sat on the live ellipse (walk 7 A6 jaws / A18 west seat).
//
// Constraints that reference a removed/replaced entity are dropped (same as
// Sketch::remove_entity), except the remapped curve roles above. End-segment
// line trim keeps the entity id, so its constraints remain (endpoints may
// move).
// Returns false if the entity is missing/unsupported or has no trimmable
// intersection near the pick.
bool trim_entity(Sketch& s, const std::string& entity_id, double px, double py);

// Extend a LINE's nearest-to-pick endpoint along the line until the first
// forward intersection with another non-construction entity (other lines as
// segments, circles as full circles). Updates that endpoint in place (entity
// id unchanged). Circles/arcs and other kinds are unsupported in v1 (false).
// Returns false if missing/unsupported or no forward intersection.
bool extend_entity(Sketch& s, const std::string& entity_id, double px,
                   double py);

// Linear pattern: create count-1 translated copies of each entity (offset
// i*(dx,dy) for i = 1..count-1). Lines: both endpoints; circles: center
// (radius kept); arcs: center shifted, radius/angles kept. Construction
// flags copy through. count < 2 or zero direction → empty, unchanged.
// Returns ids of all newly created copies (input order, then copy index).
std::vector<std::string> pattern_entities(Sketch& s,
                                          const std::vector<std::string>& entity_ids,
                                          double dx, double dy, int count);

// Circular sketch pattern about (cx, cy). Count is total instances including
// the seed. Copies are profile circles with Equal radius to the seed; centres
// sit on a construction layout circle through the seed centre (not a profile).
// Construction radial lines of Equal length keep pitch when the seed's 94
// moves. count < 2, |total_angle| ≈ 0, or empty ids → empty, unchanged.
// total_angle is radians. Returns ids of the new profile copies.
std::vector<std::string> circular_pattern_entities(
    Sketch& s, const std::vector<std::string>& entity_ids, double cx, double cy,
    int count, double total_angle);

// Mirror geometry about an axis line. Copies keep type; Symmetric relations
// pin reflected points. Arc angles come from reflected endpoints (not −end,−start).
std::vector<std::string> mirror_entities(Sketch& s,
                                         const std::vector<std::string>& entity_ids,
                                         const std::string& axis_id);

}  // namespace sx::sketch_tools
