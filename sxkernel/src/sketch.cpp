#include "sx/sketch.hpp"

#include <string>
#include <vector>

namespace sx {

std::array<double, 3> SketchPlane::normal() const {
    return {x_dir[1] * y_dir[2] - x_dir[2] * y_dir[1],
            x_dir[2] * y_dir[0] - x_dir[0] * y_dir[2],
            x_dir[0] * y_dir[1] - x_dir[1] * y_dir[0]};
}

Sketch::Sketch(std::string name, SketchPlane plane)
    : id_(EntityId::generate()), name_(std::move(name)), plane_(plane) {}

void Sketch::set_plane(SketchPlane plane) {
    plane_ = std::move(plane);
    revision_++;
}

TopoDS_Shape Sketch::profile_face(std::string* err) const {
    // All selectable solid regions (Selected Contours default = all). Nested
    // wires remain outer+holes; disjoint regions fuse as a compound of faces.
    // A dangling open chain does not erase contour_faces, but a whole-sketch
    // extrude still refuses it with the existing open-loop message.
    bool stray = false;
    std::string ignored;
    contour_faces_impl(&ignored, &stray);
    if (stray) {
        if (err) *err = "profile has an open loop";
        return {};
    }
    return profile_face_selected({}, err);
}

std::vector<TopoDS_Shape> Sketch::contour_faces(std::string* err) const {
    return contour_faces_impl(err, nullptr, false);
}

std::vector<TopoDS_Shape> Sketch::contour_faces(const SketchRegionRules& rules,
                                                SketchRegionRuleReport* report,
                                                std::string* err) const {
    return contour_faces_impl(err, nullptr, false, true, rules, report);
}

std::vector<TopoDS_Shape> Sketch::arrangement_faces(std::string* err) const {
    return contour_faces_impl(err, nullptr, true);
}

std::vector<TopoDS_Shape> Sketch::chained_faces(std::string* err) const {
    return contour_faces_impl(err, nullptr, false, false);
}

}  // namespace sx
