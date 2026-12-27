#include "sx_sim.hpp"

#include "sx_document.hpp"

#include <godot_cpp/core/class_db.hpp>

using namespace godot;

namespace sx_godot {

void SxSim::bind(const Ref<SxDocument>& doc) { doc_ = doc; }

Dictionary SxSim::stability(const PackedStringArray& bodies, const String& frame,
                            const PackedFloat64Array& gravity, double contact_tol_mm,
                            const String& material) const {
    if (doc_.is_null()) return {};
    return doc_->sim_stability(bodies, frame, gravity, contact_tol_mm, material);
}

Dictionary SxSim::motion(const String& joint, double from, double to, int steps) const {
    if (doc_.is_null()) return {};
    return doc_->sim_motion(joint, from, to, steps);
}

Dictionary SxSim::drop(const PackedStringArray& bodies, const String& frame,
                       double height_mm) const {
    if (doc_.is_null()) return {};
    return doc_->sim_drop(bodies, frame, height_mm);
}

Dictionary SxSim::quick_cantilever(double force_n, double length_mm, double e_mpa, double width_mm,
                                   double thickness_mm) const {
    if (doc_.is_null()) return {};
    return doc_->sim_quick_cantilever(force_n, length_mm, e_mpa, width_mm, thickness_mm);
}

Dictionary SxSim::quick_hoop(double pressure_mpa, double radius_mm, double thickness_mm) const {
    if (doc_.is_null()) return {};
    return doc_->sim_quick_hoop(pressure_mpa, radius_mm, thickness_mm);
}

Dictionary SxSim::quick_beam(double force_n, double length_mm, double e_mpa, double i_mm4) const {
    if (doc_.is_null()) return {};
    return doc_->sim_quick_beam(force_n, length_mm, e_mpa, i_mm4);
}

PackedVector3Array SxSim::print_mesh_points(const String& body_id) const {
    if (doc_.is_null()) return {};
    return doc_->print_mesh_points(body_id);
}

void SxSim::_bind_methods() {
    ClassDB::bind_method(D_METHOD("bind", "doc"), &SxSim::bind);
    ClassDB::bind_method(D_METHOD("stability", "bodies", "frame", "gravity", "contact_tol_mm",
                                  "material"),
                         &SxSim::stability, DEFVAL(PackedStringArray()), DEFVAL("as_placed"),
                         DEFVAL(PackedFloat64Array()), DEFVAL(0.05), DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("motion", "joint", "from", "to", "steps"), &SxSim::motion,
                         DEFVAL(24));
    ClassDB::bind_method(D_METHOD("drop", "bodies", "frame", "height_mm"), &SxSim::drop,
                         DEFVAL(PackedStringArray()), DEFVAL("print"), DEFVAL(50.0));
    ClassDB::bind_method(D_METHOD("quick_cantilever", "force_n", "length_mm", "e_mpa", "width_mm",
                                  "thickness_mm"),
                         &SxSim::quick_cantilever);
    ClassDB::bind_method(D_METHOD("quick_hoop", "pressure_mpa", "radius_mm", "thickness_mm"),
                         &SxSim::quick_hoop);
    ClassDB::bind_method(D_METHOD("quick_beam", "force_n", "length_mm", "e_mpa", "i_mm4"),
                         &SxSim::quick_beam);
    ClassDB::bind_method(D_METHOD("print_mesh_points", "body_id"), &SxSim::print_mesh_points);
}

}  // namespace sx_godot
