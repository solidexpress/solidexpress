#include "sx_document.hpp"
#include "sx_document_internal.hpp"
#include "sx_sketch.hpp"

#include <godot_cpp/core/class_db.hpp>

#include <cctype>
#include <cstdio>
#include "sx/section_cap.hpp"
#include "sx/commands_boolean.hpp"
#include "sx/commands_draft.hpp"
#include "sx/commands_dress.hpp"
#include "sx/commands_graph.hpp"
#include "sx/commands_hollow.hpp"
#include "sx/commands_sketch.hpp"
#include "sx/commands_transform.hpp"
#include <cmath>
#include <limits>
#include <optional>
#include <BRepAdaptor_Surface.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Quaternion.hxx>
#include <gp_Vec.hxx>
#include <type_traits>
#include <variant>
#include "sx/assembly_ops.hpp"
#include "sx/autodim.hpp"
#include "sx/cam.hpp"
#include "sx/catalog.hpp"
#include "sx/diagnose.hpp"
#include "sx/drawing_doc.hpp"
#include "sx/drawings.hpp"
#include "sx/dxf.hpp"
#include "sx/exactness.hpp"
#include "sx/fea.hpp"
#include "sx/result.hpp"
#include "sx/joints.hpp"
#include "sx/pdf.hpp"
#include "sx/print.hpp"
#include "sx/query.hpp"
#include "sx/rules.hpp"
#include "sx/sheet_metal.hpp"
#include "sx/sketch3d.hpp"
#include "sx/specialized.hpp"
#include "sx/thread_standards.hpp"
#include "sx/user_feature.hpp"
#include "sx/custom_feature.hpp"
#include "sx/xref.hpp"
#include "sx/materials.hpp"
#include "sx/mates.hpp"
#include "sx/measure.hpp"
#include "sx/features.hpp"
#include "sx/parameters.hpp"
#include "sx/interop.hpp"
#include "sx/sketch_json.hpp"
#include "sx/sketch_regions.hpp"
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

#include "sx/cards.hpp"
#include "sx/context.hpp"
#include "sx/log.hpp"
#include "sx/pick.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sxp.hpp"
#include "sx/tessellate.hpp"

#include <array>
#include <exception>
#include <functional>
#include <string>
#include <vector>

using namespace godot;

namespace sx_godot {

static Dictionary op_result_to_dict(const sx::OpResult& r) {
    Dictionary out;
    out["state"] = to_gd(sx::to_string(r.state));
    PackedStringArray ids;
    for (const auto& id : r.ids) ids.push_back(to_gd(id.str()));
    out["ids"] = ids;
    out["message"] = to_gd(r.message);
    out["code"] = to_gd(r.code);
    out["solver"] = to_gd(r.solver);
    return out;
}

String SxDocument::card_markdown(const String& entity_id) const {
    const sx::Card* c = doc_->cards().find(parse_id(entity_id));
    if (!c) return String();
    String md = to_gd(c->to_markdown());
    // Surface the feature digest on the selection card (Wave 3.2).
    for (const auto& f : doc_->graph().timeline()) {
        if (f.output_body == c->id || (!c->relations.empty() && f.output_body == c->relations[0])) {
            md += "\n\n## Feature\n\n";
            md += to_gd(sx::card_digest(f));
            break;
        }
    }
    return md;
}
void SxDocument::set_card_alias(const String& entity_id, const String& text) {
    doc_->cards().set_alias(parse_id(entity_id), to_std(text));
}
void SxDocument::set_card_notes(const String& entity_id, const String& text) {
    doc_->cards().set_notes(parse_id(entity_id), to_std(text));
}
String SxDocument::get_card_alias(const String& entity_id) const {
    const sx::Card* c = doc_->cards().find(parse_id(entity_id));
    return c ? to_gd(c->aliases) : String();
}
String SxDocument::get_card_notes(const String& entity_id) const {
    const sx::Card* c = doc_->cards().find(parse_id(entity_id));
    return c ? to_gd(c->notes) : String();
}
String SxDocument::export_context() const {
    return to_gd(sx::export_context_markdown(*doc_));
}
Array SxDocument::graph_features() const {
    Array out;
    for (const auto& f : doc_->graph().timeline()) {
        Dictionary d;
        d["id"] = to_gd(f.id.str());
        d["name"] = to_gd(f.name);
        d["type"] = to_gd(sx::to_string(f.type));
        d["suppressed"] = f.suppressed;
        d["params"] = to_gd(f.params.dump());
        d["output_body"] = f.output_body.is_null() ? String() : to_gd(f.output_body.str());
        PackedStringArray extras;
        for (const auto& id : f.output_bodies) extras.push_back(to_gd(id.str()));
        d["output_bodies"] = extras;
        d["cutter_id"] = f.params.contains("cutter_id") && f.params["cutter_id"].is_string()
                             ? to_gd(f.params["cutter_id"].get<std::string>())
                             : String();
        d["mode"] = f.params.contains("mode") && f.params["mode"].is_string()
                        ? to_gd(f.params["mode"].get<std::string>())
                        : String();
        d["fit"] = f.params.contains("fit") && f.params["fit"].is_string()
                       ? to_gd(f.params["fit"].get<std::string>())
                       : String();
        d["source"] = f.params.contains("source") && f.params["source"].is_string()
                          ? to_gd(f.params["source"].get<std::string>())
                          : String();
        const bool failed = !last_failed_fid_.empty() && f.id.str() == last_failed_fid_;
        d["failed"] = failed;
        d["error"] = failed ? to_gd(last_graph_error_) : String();
        String warning;
        for (const auto& w : doc_->graph().warnings())
            if (w.first == f.id.str()) warning = to_gd(w.second);
        d["warning"] = warning;
        String ctx_id;
        if (f.params.contains("context")) ctx_id = to_gd(f.params["context"].get<std::string>());
        d["context_id"] = ctx_id;
        d["context_stale"] = !ctx_id.is_empty() && sx::is_context_stale(*doc_, parse_id(ctx_id));
        if (f.type == sx::FeatureType::IfBlock) {
            d["condition"] = f.params.contains("condition")
                                 ? to_gd(f.params["condition"].is_string()
                                             ? f.params["condition"].get<std::string>()
                                             : f.params["condition"].dump())
                                 : String();
            d["evaluated_branch"] = f.params.contains("last_branch") &&
                                            f.params["last_branch"].is_string()
                                        ? to_gd(f.params["last_branch"].get<std::string>())
                                        : String();
        }
        if (f.type == sx::FeatureType::ForBlock) {
            d["var"] = to_gd(f.params.value("var", f.params.value("variable", "i")));
            d["combine"] = to_gd(f.params.value("combine", "union"));
            d["iteration_count"] = f.params.value("last_iterations", 0);
        }
        out.push_back(d);
    }
    return out;
}
bool SxDocument::apply_graph_edit(const std::string& label,
                                  const std::function<bool()>& mutate) {
    nlohmann::json before = doc_->graph().to_json();
    const uint64_t rev0 = doc_->revision();
    if (!mutate()) return false;
    std::string err;
    if (!doc_->graph().regenerate(*doc_, &err)) {
        sx::log::error(label + ": " + err);
        // Blame the offending feature before the revert wipes the graph state;
        // the timeline badges the row if the feature still exists afterwards.
        const sx::EntityId failed = doc_->graph().last_failed_feature();
        last_failed_fid_ = failed.is_null() ? std::string() : failed.str();
        last_graph_error_ = err;
        last_op_result_ = op_result_to_dict(doc_->graph().last_result());
        doc_->set_graph(sx::FeatureGraph::from_json(before));
        doc_->graph().regenerate(*doc_, nullptr);
        doc_->restore_revision(rev0);
        return false;
    }
    last_failed_fid_.clear();
    last_graph_error_.clear();
    last_op_result_ = op_result_to_dict(doc_->graph().last_result());
    // Snapshot AFTER regenerate so minted pattern output_bodies / heal reports
    // round-trip. push_executed: regenerate already ran — do not re-execute
    // (that would mint a second set of pattern body ids and orphan the first).
    nlohmann::json after = doc_->graph().to_json();
    stack_.push_executed(std::make_unique<sx::GraphSnapshotCommand>(
            label, std::move(before), std::move(after)));
    return true;
}
String SxDocument::graph_add_primitive(const String& kind, double a, double b, double c,
                                       const Vector3& origin) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("add " + to_std(kind), [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Primitive;
        // Pretty timeline name in the same undo step as the add (not a second rename).
        std::string k = to_std(kind);
        if (!k.empty()) {
            k[0] = static_cast<char>(std::toupper(static_cast<unsigned char>(k[0])));
            f.name = k;
        }
        f.params = {{"kind", to_std(kind)}, {"a", a}, {"b", b}, {"c", c},
                    {"origin", {origin.x, origin.y, origin.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_extrude(const String& sketch_fid, double distance,
                                     bool symmetric, const String& op,
                                     const String& target_fid, const String& end,
                                     double thin_thickness, const String& thin_type,
                                     bool flip_side, const Array& selected_contours,
                                     const String& to_face, double draft_deg,
                                     bool draft_inward) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("extrude", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Extrude;
        std::string end_s = to_std(end);
        if (end_s.empty()) end_s = "blind";
        bool sym = symmetric || end_s == "midplane";
        f.params = {{"sketch", to_std(sketch_fid)}, {"distance", distance},
                    {"symmetric", sym}, {"op", to_std(op)}, {"end", end_s}};
        if (!target_fid.is_empty()) f.params["target"] = to_std(target_fid);
        if (thin_thickness > 0.0) {
            f.params["thin_thickness"] = thin_thickness;
            std::string tt = to_std(thin_type);
            if (tt.empty()) tt = "one_side";
            f.params["thin_type"] = tt;
        }
        // Flip Side applies to thin wall OR open-profile cut (SW Flip Side to Cut).
        if (flip_side) f.params["flip_side"] = true;
        if (selected_contours.size() > 0) {
            nlohmann::json arr = nlohmann::json::array();
            for (int i = 0; i < selected_contours.size(); ++i) {
                arr.push_back(static_cast<int>(selected_contours[i]));
            }
            f.params["selected_contours"] = arr;
        }
        // Optional Up To Surface target. Empty keeps every existing caller working.
        if (!to_face.is_empty()) f.params["to_face"] = to_std(to_face);
        if (std::abs(draft_deg) > 1e-12) {
            f.params["draft_deg"] = draft_deg;
            f.params["draft_inward"] = draft_inward;
        }
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_revolve(const String& sketch_fid, const Vector2& axis_point,
                                     const Vector2& axis_dir, double angle, const String& op,
                                     const String& target_fid) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("revolve", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Revolve;
        f.params = {{"sketch", to_std(sketch_fid)},
                    {"axis_point", {axis_point.x, axis_point.y}},
                    {"axis_dir", {axis_dir.x, axis_dir.y}},
                    {"angle", angle},
                    {"op", to_std(op)}};
        if (!target_fid.is_empty()) f.params["target"] = to_std(target_fid);
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_sweep(const String& sketch_fid, const PackedVector3Array& path) {
    if (path.size() < 2) return {};
    nlohmann::json path_json = nlohmann::json::array();
    for (int i = 0; i < path.size(); ++i) {
        const Vector3& p = path[i];
        path_json.push_back({p.x, p.y, p.z});
    }
    sx::EntityId fid;
    bool ok = apply_graph_edit("sweep", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Sweep;
        f.params["sketch"] = to_std(sketch_fid);
        f.params["path"] = path_json;
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_sweep_along_path(const String& sketch_fid, const String& path_fid,
                                              const PackedStringArray& guide_fids, bool contact) {
    if (sketch_fid.is_empty() || path_fid.is_empty()) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("sweep", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Sweep;
        f.params["sketch"] = to_std(sketch_fid);
        f.params["path_feature"] = to_std(path_fid);
        if (contact) f.params["contact"] = true;
        if (guide_fids.size() > 0) {
            nlohmann::json guides = nlohmann::json::array();
            for (int i = 0; i < guide_fids.size(); ++i) guides.push_back(to_std(guide_fids[i]));
            f.params["guides"] = guides;
        }
        // Swept Boss on a part that already has a body fuses onto it. An
        // empty part (hex key) stays op=new so the first solid is a new body.
        std::string target;
        for (const auto& existing : doc_->graph().timeline()) {
            if (!existing.output_body.is_null()) target = existing.id.str();
        }
        if (!target.empty()) {
            f.params["op"] = "fuse";
            f.params["target"] = target;
        }
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_path(const PackedStringArray& sketch_fids, const String& mode) {
    if (sketch_fids.size() < 1) return {};
    nlohmann::json sketches = nlohmann::json::array();
    for (int i = 0; i < sketch_fids.size(); ++i) sketches.push_back(to_std(sketch_fids[i]));
    std::string m = to_std(mode);
    if (m.empty()) m = "join_endpoints";
    sx::EntityId fid;
    bool ok = apply_graph_edit("path", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Path;
        f.params["sketches"] = sketches;
        f.params["mode"] = m;
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_loft(const PackedStringArray& sketch_fids, bool ruled,
                                  const PackedStringArray& guide_fids) {
    if (sketch_fids.size() < 2) return {};
    nlohmann::json sketches = nlohmann::json::array();
    for (int i = 0; i < sketch_fids.size(); ++i) sketches.push_back(to_std(sketch_fids[i]));
    nlohmann::json guides = nlohmann::json::array();
    for (int i = 0; i < guide_fids.size(); ++i) guides.push_back(to_std(guide_fids[i]));
    sx::EntityId fid;
    bool ok = apply_graph_edit("loft", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Loft;
        f.params["sketches"] = sketches;
        f.params["ruled"] = ruled;
        if (!guides.empty()) f.params["guides"] = guides;
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_dressup(bool fillet, const String& target_fid,
                                     const PackedStringArray& edge_ids, double value) {
    // Store durable edge UUIDs (ADR-002). Legacy integer indices still load via
    // resolve_topo_shape; Godot JSON round-trips would turn ints into floats.
    nlohmann::json edges = nlohmann::json::array();
    for (int i = 0; i < edge_ids.size(); ++i) {
        auto eid = parse_id(edge_ids[i]);
        const std::string edge_s = eid.is_null() ? to_std(edge_ids[i]) : eid.str();
        auto ref = doc_->find_subshape(eid);
        if (ref && ref->kind == sx::EntityKind::Edge) {
            edges.push_back(edge_s);
            continue;
        }
        // A refused fillet regenerates the body and mints new edge ids. The
        // selection still names the previous id; the graph remembers its
        // geometry so the next fillet can find the rebuilt edge.
        if (doc_->graph().cues().find(edge_s) != nullptr) {
            edges.push_back(edge_s);
            continue;
        }
        sx::log::error("graph_add_dressup: not an edge id");
        return {};
    }
    if (edges.empty()) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit(fillet ? "fillet" : "chamfer", [&] {
        sx::Feature f;
        f.type = fillet ? sx::FeatureType::Fillet : sx::FeatureType::Chamfer;
        f.params = {{"target", to_std(target_fid)},
                    {fillet ? "radius" : "distance", value},
                    {"edges", edges}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_fillet(const String& target_fid, const PackedStringArray& edge_ids,
                                    double radius) {
    return graph_add_dressup(true, target_fid, edge_ids, radius);
}
String SxDocument::graph_add_chamfer(const String& target_fid, const PackedStringArray& edge_ids,
                                     double distance) {
    return graph_add_dressup(false, target_fid, edge_ids, distance);
}
String SxDocument::graph_add_hole(const String& target_fid, const String& type,
                                  const Vector3& position, const Vector3& direction,
                                  double diameter, double depth, double cb_diameter, double cb_depth,
                                  double cs_diameter, double cs_angle_deg) {
    if (diameter <= 0.0) return {};
    std::string htype = to_std(type);
    if (htype != "simple" && htype != "counterbore" && htype != "countersink" &&
        htype != "hex")
        return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("hole", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Hole;
        f.params = {{"target", to_std(target_fid)},
                    {"type", htype},
                    {"position", {position.x, position.y, position.z}},
                    {"direction", {direction.x, direction.y, direction.z}},
                    {"diameter", diameter},
                    {"depth", depth},
                    {"cb_diameter", cb_diameter},
                    {"cb_depth", cb_depth},
                    {"cs_diameter", cs_diameter},
                    {"cs_angle_deg", cs_angle_deg}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_import_step(const String& path, double scale) {
    if (path.is_empty()) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("import step", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::ImportStep;
        f.params = {{"path", to_std(path)},
                    {"index", 0},
                    {"scale", scale}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_import_stl(const String& path, double scale) {
    if (path.is_empty()) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("import stl", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::ImportStl;
        f.params = {{"path", to_std(path)},
                    {"scale", scale}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_boolean(const String& op, const String& target_fid,
                                     const String& tool_fid) {
    if (target_fid.is_empty() || tool_fid.is_empty() || target_fid == tool_fid) return {};
    std::string op_name = to_std(op);
    if (op_name != "fuse" && op_name != "cut" && op_name != "common") return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit(op_name, [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Boolean;
        f.params = {{"op", op_name},
                    {"target", to_std(target_fid)},
                    {"tool", to_std(tool_fid)}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
bool SxDocument::graph_set_params(const String& fid, const String& params_json) {
    nlohmann::json p;
    try {
        p = nlohmann::json::parse(to_std(params_json));
    } catch (...) {
        return false;
    }
    return apply_graph_edit("edit feature", [&] {
        return doc_->graph().set_params(parse_id(fid), std::move(p));
    });
}
bool SxDocument::graph_set_params_no_regen(const String& fid, const String& params_json) {
    nlohmann::json p;
    try {
        p = nlohmann::json::parse(to_std(params_json));
    } catch (...) {
        return false;
    }
    return doc_->graph().set_params(parse_id(fid), std::move(p));
}
bool SxDocument::graph_set_suppressed(const String& fid, bool suppressed) {
    return apply_graph_edit(suppressed ? "suppress feature" : "unsuppress feature", [&] {
        return doc_->graph().set_suppressed(parse_id(fid), suppressed);
    });
}
bool SxDocument::graph_remove(const String& fid) {
    return apply_graph_edit("delete feature", [&] {
        return doc_->graph().remove(parse_id(fid));
    });
}
bool SxDocument::graph_move(const String& fid, int new_index) {
    return apply_graph_edit("move feature", [&] {
        return doc_->graph().move(parse_id(fid), new_index);
    });
}
bool SxDocument::graph_rename(const String& fid, const String& name) {
    return apply_graph_edit("rename feature", [&] {
        return doc_->graph().rename(parse_id(fid), to_std(name));
    });
}
bool SxDocument::graph_rename_no_undo(const String& fid, const String& name) {
    return doc_->graph().rename(parse_id(fid), to_std(name));
}
Dictionary SxDocument::graph_regenerate() {
    Dictionary out;
    std::string err;
    bool ok = doc_->graph().regenerate(*doc_, &err);
    last_op_result_ = op_result_to_dict(doc_->graph().last_result());
    if (ok) {
        last_failed_fid_.clear();
        last_graph_error_.clear();
    } else {
        const sx::EntityId failed = doc_->graph().last_failed_feature();
        last_failed_fid_ = failed.is_null() ? std::string() : failed.str();
        last_graph_error_ = err;
    }
    out["ok"] = ok;
    out["error"] = to_gd(err);
    out["ids"] = last_op_result_.get("ids", PackedStringArray());
    out["state"] = last_op_result_.get("state", String());
    out["message"] = last_op_result_.get("message", String());
    out["solver"] = last_op_result_.get("solver", String());
    return out;
}
Dictionary SxDocument::graph_last_result() const {
    return last_op_result_;
}
bool SxDocument::graph_set_rollback(int index) {
    return apply_graph_edit("rollback", [&] {
        return doc_->graph().set_rollback(index);
    });
}
int SxDocument::graph_rollback() const {
    return doc_->graph().rollback();
}
bool SxDocument::set_variable(const String& name, const String& expr) {
    if (name.is_empty()) return false;
    // Keep the write even when regenerate fails (same policy as remove_variable).
    // Jaw AF chips must not report "Failed to set jaw_af" just because a
    // dependent hex/feature rejects the new value — badge the feature instead.
    nlohmann::json before = doc_->graph().to_json();
    doc_->graph().variables().set(to_std(name), to_std(expr));
    nlohmann::json after = doc_->graph().to_json();
    std::string err;
    if (!doc_->graph().regenerate(*doc_, &err)) {
        const sx::EntityId failed = doc_->graph().last_failed_feature();
        last_failed_fid_ = failed.is_null() ? std::string() : failed.str();
        last_graph_error_ = err;
        last_op_result_ = op_result_to_dict(doc_->graph().last_result());
        if (!err.empty()) sx::log::error(std::string("set variable: ") + err);
    } else {
        last_failed_fid_.clear();
        last_graph_error_.clear();
        last_op_result_ = op_result_to_dict(doc_->graph().last_result());
    }
    stack_.push(*doc_, std::make_unique<sx::GraphSnapshotCommand>(
        "set variable", std::move(before), std::move(after)));
    return true;
}
String SxDocument::last_graph_error() const {
    return to_gd(last_graph_error_);
}
PackedStringArray SxDocument::graph_warnings() const {
    PackedStringArray out;
    for (const auto& w : doc_->graph().warnings()) out.push_back(to_gd(w.second));
    return out;
}
void SxDocument::set_kernel_log(const String& path) {
    sx::log::set_file_sink(to_std(path));
}
bool SxDocument::remove_variable(const String& name) {
    // Unlike other graph edits, keep the removal even when regenerate fails
    // (features may still reference the name). Undo restores the prior
    // snapshot; graph_regenerate exposes the error.
    nlohmann::json before = doc_->graph().to_json();
    if (!doc_->graph().variables().remove(to_std(name))) return false;
    nlohmann::json after = doc_->graph().to_json();
    std::string err;
    if (!doc_->graph().regenerate(*doc_, &err) && !err.empty()) {
        sx::log::error(std::string("remove variable: ") + err);
    }
    stack_.push(*doc_, std::make_unique<sx::GraphSnapshotCommand>(
        "remove variable", std::move(before), std::move(after)));
    return true;
}
Array SxDocument::list_variables() const {
    Array out;
    std::map<std::string, double> values;
    std::string eval_err;
    try {
        values = doc_->graph().variables().evaluate();
    } catch (const std::exception& e) {
        eval_err = e.what();
    }
    const double nan = std::numeric_limits<double>::quiet_NaN();
    for (const auto& e : doc_->graph().variables().entries()) {
        Dictionary d;
        d["name"] = to_gd(e.first);
        d["expr"] = to_gd(e.second);
        auto it = values.find(e.first);
        if (it != values.end()) {
            d["value"] = it->second;
            d["error"] = String();
        } else {
            d["value"] = nan;
            d["error"] = to_gd(eval_err.empty() ? "evaluation failed" : eval_err);
        }
        d["read_only"] = doc_->graph().variables().expr_is_driven(e.first);
        d["exposed"] = true;
        if (const auto* m = doc_->graph().variables().meta(e.first)) {
            d["label"] = to_gd(m->label);
            d["description"] = to_gd(m->description);
            d["group"] = to_gd(m->group);
            d["unit"] = to_gd(m->unit);
            d["exposed"] = m->exposed;
            if (m->read_only) d["read_only"] = true;
            if (m->min) d["min"] = *m->min;
            if (m->max) d["max"] = *m->max;
            if (m->step) d["step"] = *m->step;
            if (!m->choices.empty()) {
                Array ch;
                for (const auto& c : m->choices) {
                    if (c.is_number()) ch.push_back(c.get<double>());
                    else if (c.is_string()) ch.push_back(to_gd(c.get<std::string>()));
                    else ch.push_back(to_gd(c.dump()));
                }
                d["choices"] = ch;
            }
        }
        out.push_back(d);
    }
    return out;
}

namespace {
Dictionary json_obj_to_dict(const nlohmann::json& j) {
    Dictionary d;
    if (!j.is_object()) return d;
    for (auto it = j.begin(); it != j.end(); ++it) {
        const auto& v = it.value();
        String k = to_gd(it.key());
        if (v.is_string()) d[k] = to_gd(v.get<std::string>());
        else if (v.is_boolean()) d[k] = v.get<bool>();
        else if (v.is_number_integer()) d[k] = static_cast<int64_t>(v.get<int64_t>());
        else if (v.is_number()) d[k] = v.get<double>();
        else if (v.is_array()) {
            Array a;
            for (const auto& x : v) {
                if (x.is_string()) a.push_back(to_gd(x.get<std::string>()));
                else if (x.is_number()) a.push_back(x.get<double>());
                else if (x.is_object()) a.push_back(json_obj_to_dict(x));
                else a.push_back(to_gd(x.dump()));
            }
            d[k] = a;
        } else if (v.is_object())
            d[k] = json_obj_to_dict(v);
        else d[k] = to_gd(v.dump());
    }
    return d;
}
}  // namespace

Array SxDocument::list_all_parameters() const {
    Array out;
    for (const auto& p : sx::list_all_parameters(doc_->graph())) {
        Dictionary d;
        d["key"] = to_gd(p.key);
        d["name"] = to_gd(p.key);
        d["kind"] = to_gd(p.kind);
        d["feature_id"] = to_gd(p.feature_id);
        d["feature_name"] = to_gd(p.feature_name);
        d["param"] = to_gd(p.param);
        d["expr"] = to_gd(p.expr);
        d["value"] = p.value;
        d["driving"] = p.driving;
        d["weak"] = p.weak;
        d["exposed"] = p.exposed;
        d["read_only"] = p.read_only;
        d["label"] = to_gd(p.meta.label);
        d["description"] = to_gd(p.meta.description);
        d["group"] = to_gd(p.meta.group);
        d["unit"] = to_gd(p.meta.unit);
        if (p.meta.min) d["min"] = *p.meta.min;
        if (p.meta.max) d["max"] = *p.meta.max;
        if (p.meta.step) d["step"] = *p.meta.step;
        out.push_back(d);
    }
    return out;
}

bool SxDocument::set_variable_meta(const String& name, const Dictionary& meta) {
    nlohmann::json j = nlohmann::json::object();
    Array keys = meta.keys();
    for (int i = 0; i < keys.size(); ++i) {
        String k = keys[i];
        Variant v = meta[k];
        std::string ks = to_std(k);
        if (v.get_type() == Variant::BOOL) j[ks] = bool(v);
        else if (v.get_type() == Variant::FLOAT || v.get_type() == Variant::INT)
            j[ks] = double(v);
        else if (v.get_type() == Variant::ARRAY) {
            nlohmann::json arr = nlohmann::json::array();
            Array a = v;
            for (int n = 0; n < a.size(); ++n) {
                Variant x = a[n];
                if (x.get_type() == Variant::FLOAT || x.get_type() == Variant::INT)
                    arr.push_back(double(x));
                else
                    arr.push_back(to_std(String(x)));
            }
            j[ks] = std::move(arr);
        } else
            j[ks] = to_std(String(v));
    }
    sx::VariableMeta m = sx::variable_meta_from_json(j);
    nlohmann::json before = doc_->graph().to_json();
    if (!doc_->graph().variables().set_meta(to_std(name), m)) return false;
    nlohmann::json after = doc_->graph().to_json();
    stack_.push(*doc_, std::make_unique<sx::GraphSnapshotCommand>(
        "set variable meta", std::move(before), std::move(after)));
    return true;
}

Dictionary SxDocument::promote_variable(const String& model_key, const String& user_name) {
    nlohmann::json before = doc_->graph().to_json();
    auto r = sx::promote_to_variable(doc_->graph(), to_std(model_key), to_std(user_name));
    Dictionary d;
    d["ok"] = r.ok;
    d["error"] = to_gd(r.error);
    d["variable"] = to_gd(r.variable);
    d["bound_key"] = to_gd(r.bound_key);
    if (r.ok) {
        std::string err;
        doc_->graph().regenerate(*doc_, &err);
        nlohmann::json after = doc_->graph().to_json();
        stack_.push(*doc_, std::make_unique<sx::GraphSnapshotCommand>(
            "promote variable", std::move(before), std::move(after)));
    }
    return d;
}

bool SxDocument::set_model_parameter(const String& model_key, const String& expr) {
    nlohmann::json before = doc_->graph().to_json();
    std::string err;
    if (!sx::set_model_parameter(doc_->graph(), to_std(model_key), to_std(expr), &err))
        return false;
    if (!doc_->graph().regenerate(*doc_, &err) && !err.empty()) {
        sx::log::error(std::string("set model parameter: ") + err);
    }
    nlohmann::json after = doc_->graph().to_json();
    stack_.push(*doc_, std::make_unique<sx::GraphSnapshotCommand>(
        "set model parameter", std::move(before), std::move(after)));
    return true;
}

String SxDocument::emit_parameter_schema() const {
    return to_gd(sx::emit_customize_schema(*doc_).dump(2));
}

Dictionary SxDocument::apply_parameter_batch(const Dictionary& overrides) {
    std::map<std::string, std::string> ov;
    Array keys = overrides.keys();
    for (int i = 0; i < keys.size(); ++i) {
        String k = keys[i];
        ov[to_std(k)] = to_std(String(overrides[k]));
    }
    nlohmann::json before = doc_->graph().to_json();
    auto r = sx::apply_parameter_batch(*doc_, ov, true);
    nlohmann::json after = doc_->graph().to_json();
    stack_.push(*doc_, std::make_unique<sx::GraphSnapshotCommand>(
        "apply parameter batch", std::move(before), std::move(after)));
    Dictionary d;
    d["ok"] = r.ok;
    d["exit_code"] = r.exit_code;
    d["error"] = to_gd(r.error);
    d["message"] = to_gd(r.error);
    d["volume_mm3"] = r.volume_mm3;
    d["mass_g"] = r.mass_g;
    d["print_checks"] = json_obj_to_dict(r.print_checks);
    d["solver"] = json_obj_to_dict(r.solver.to_json());
    Dictionary resolved;
    for (const auto& [k, v] : r.resolved) resolved[to_gd(k)] = v;
    d["resolved_params"] = resolved;
    Array warns;
    for (const auto& w : r.warnings) warns.push_back(to_gd(w));
    d["warnings"] = warns;
    return d;
}

Dictionary SxDocument::export_variants() const {
    return json_obj_to_dict(sx::configurations_report(*doc_));
}

Dictionary SxDocument::configurations_report() const {
    return json_obj_to_dict(sx::configurations_report(*doc_));
}

Dictionary SxDocument::customize_render(const String& params_json, const String& out_path) {
    nlohmann::json params = nlohmann::json::object();
    try {
        std::string t = to_std(params_json);
        if (!t.empty()) params = nlohmann::json::parse(t);
    } catch (const std::exception& e) {
        Dictionary d;
        d["ok"] = false;
        d["exit_code"] = 2;
        d["message"] = to_gd(e.what());
        return d;
    }
    auto r = sx::customize_render(*doc_, params, to_std(out_path));
    Dictionary d = json_obj_to_dict(r.json);
    d["exit_code"] = r.exit_code;
    return d;
}
String SxDocument::add_datum_plane(const Vector3& point, const Vector3& normal) {
    auto id = doc_->add_datum_plane({point.x, point.y, point.z},
                                    {normal.x, normal.y, normal.z});
    return to_gd(id.str());
}
String SxDocument::add_datum_axis(const Vector3& point, const Vector3& dir) {
    auto id =
        doc_->add_datum_axis({point.x, point.y, point.z}, {dir.x, dir.y, dir.z});
    return to_gd(id.str());
}
String SxDocument::add_datum_point(const Vector3& p) {
    auto id = doc_->add_datum_point({p.x, p.y, p.z});
    return to_gd(id.str());
}
String SxDocument::graph_add_datum_plane(const Vector3& origin, const Vector3& normal) {
    if (normal.length_squared() < 1e-12f) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("datum plane", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Datum;
        f.params = {{"kind", "plane"},
                    {"origin", {origin.x, origin.y, origin.z}},
                    {"normal", {normal.x, normal.y, normal.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_datum_axis(const Vector3& point, const Vector3& direction) {
    if (direction.length_squared() < 1e-12f) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("datum axis", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Datum;
        f.params = {{"kind", "axis"},
                    {"point", {point.x, point.y, point.z}},
                    {"direction", {direction.x, direction.y, direction.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_datum_point(const Vector3& position) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("datum point", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Datum;
        f.params = {{"kind", "point"},
                    {"position", {position.x, position.y, position.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
Array SxDocument::datum_list() const {
    Array out;
    for (const auto& d : doc_->datums()) {
        Dictionary dict;
        std::visit(
            [&](const auto& x) {
                using T = std::decay_t<decltype(x)>;
                dict["id"] = to_gd(x.id.str());
                dict["name"] = to_gd(x.name);
                if constexpr (std::is_same_v<T, sx::DatumPlane>) {
                    dict["kind"] = "plane";
                    dict["origin"] = Vector3(x.origin[0], x.origin[1], x.origin[2]);
                    dict["normal"] = Vector3(x.normal[0], x.normal[1], x.normal[2]);
                    dict["x_dir"] = Vector3(x.x_dir[0], x.x_dir[1], x.x_dir[2]);
                } else if constexpr (std::is_same_v<T, sx::DatumAxis>) {
                    dict["kind"] = "axis";
                    dict["point"] = Vector3(x.point[0], x.point[1], x.point[2]);
                    dict["direction"] =
                        Vector3(x.direction[0], x.direction[1], x.direction[2]);
                } else if constexpr (std::is_same_v<T, sx::DatumPoint>) {
                    dict["kind"] = "point";
                    dict["position"] =
                        Vector3(x.position[0], x.position[1], x.position[2]);
                }
            },
            d);
        out.push_back(dict);
    }
    return out;
}
bool SxDocument::remove_datum(const String& id) {
    auto eid = parse_id(id);
    if (eid.is_null()) return false;
    return doc_->remove_datum(eid);
}
bool SxDocument::rename_datum(const String& id, const String& name) {
    auto eid = parse_id(id);
    if (eid.is_null()) return false;
    return doc_->rename_datum(eid, to_std(name));
}
String SxDocument::graph_add_extrude_end(const String& sketch_fid, double distance,
                                         const String& end, const String& op,
                                         const String& target_fid) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("extrude", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Extrude;
        const std::string end_s = to_std(end);
        f.params = {{"sketch", to_std(sketch_fid)},
                    {"distance", distance},
                    {"end", end_s.empty() ? "blind" : end_s},
                    {"symmetric", end_s == "symmetric"},
                    {"op", to_std(op)}};
        if (!target_fid.is_empty()) f.params["target"] = to_std(target_fid);
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_fillet_var(const String& target_fid, const PackedStringArray& edge_ids,
                                        double radius, double radius2) {
    String id = graph_add_dressup(true, target_fid, edge_ids, radius);
    if (id.is_empty() || std::abs(radius2 - radius) < 1e-12) return id;
    sx::Feature* f = doc_->graph().feature(parse_id(id));
    if (f == nullptr) return id;
    f->params["radius2"] = radius2;
    apply_graph_edit("fillet radius2", [&] { return true; });
    return id;
}
String SxDocument::graph_add_direct_edit(const String& target_fid, const String& kind,
                                         const String& face_id, double distance,
                                         const Vector3& direction) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("direct edit", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::DirectEdit;
        char label[64];
        std::snprintf(label, sizeof(label), "Move face %.1f mm", distance);
        f.name = label;
        f.params = {{"target", to_std(target_fid)},
                    {"kind", to_std(kind)},
                    {"face", to_std(face_id)},
                    {"distance", distance},
                    {"direction", {direction.x, direction.y, direction.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_offset(const String& target_fid, double offset) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("offset", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Offset;
        f.params = {{"target", to_std(target_fid)}, {"offset", offset}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_push_pull(const String& target_fid, const String& face_id,
                                       double distance) {
    auto ref = doc_->find_subshape(parse_id(face_id));
    if (!ref || ref->kind != sx::EntityKind::Face) {
        sx::log::error("graph_add_push_pull: not a face id");
        return {};
    }
    // Geometric cue so regen after a free-body move can re-find the face when
    // the UUID no longer resolves. main dispatches push/pull via DirectEdit.
    auto mid = sx::measure::face_midpoint(*doc_, parse_id(face_id));
    TopoDS_Shape fs = doc_->resolve(parse_id(face_id));
    gp_Dir normal(0, 0, 1);
    if (!fs.IsNull() && fs.ShapeType() == TopAbs_FACE) {
        TopoDS_Face face = TopoDS::Face(fs);
        BRepAdaptor_Surface surf(face);
        if (surf.GetType() == GeomAbs_Plane) {
            normal = surf.Plane().Axis().Direction();
            if (face.Orientation() == TopAbs_REVERSED) normal.Reverse();
        }
    }
    sx::EntityId fid;
    bool ok = apply_graph_edit("push/pull", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::DirectEdit;
        char label[64];
        std::snprintf(label, sizeof(label), "Move face %.1f mm", distance);
        f.name = label;
        f.params = {{"target", to_std(target_fid)},
                    {"kind", "push_pull"},
                    {"face", to_std(face_id)},
                    {"distance", distance}};
        if (mid) {
            f.params["face_point"] = {(*mid)[0], (*mid)[1], (*mid)[2]};
            f.params["face_normal"] = {normal.X(), normal.Y(), normal.Z()};
        }
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_mirror(const String& target_fid, const Vector3& plane_point,
                                    const Vector3& plane_normal,
                                    const PackedStringArray& source_feature_ids,
                                    const PackedFloat64Array& exact_plane) {
    const bool exact = exact_plane.size() >= 6;
    const double px = exact ? exact_plane[0] : plane_point.x;
    const double py = exact ? exact_plane[1] : plane_point.y;
    const double pz = exact ? exact_plane[2] : plane_point.z;
    const double nx = exact ? exact_plane[3] : plane_normal.x;
    const double ny = exact ? exact_plane[4] : plane_normal.y;
    const double nz = exact ? exact_plane[5] : plane_normal.z;
    sx::EntityId fid;
    bool ok = apply_graph_edit("mirror", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Mirror;
        f.params = {{"plane_point", {px, py, pz}},
                    {"plane_normal", {nx, ny, nz}}};
        if (source_feature_ids.size() > 0) {
            nlohmann::json sources = nlohmann::json::array();
            for (int i = 0; i < source_feature_ids.size(); ++i)
                sources.push_back(to_std(source_feature_ids[i]));
            f.params["source_feature_ids"] = sources;
            if (!target_fid.is_empty()) f.params["target"] = to_std(target_fid);
        } else {
            if (target_fid.is_empty()) return false;
            f.params["target"] = to_std(target_fid);
        }
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_linear_pattern(const String& target_fid, const Vector3& direction,
                                            double spacing, int count) {
    if (count < 2) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("linear pattern", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::LinearPattern;
        f.params = {{"target", to_std(target_fid)},
                    {"direction", {direction.x, direction.y, direction.z}},
                    {"spacing", spacing},
                    {"count", count}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_circular_pattern(const String& target_fid, const Vector3& axis_point,
                                              const Vector3& axis_dir, int count,
                                              double total_angle) {
    if (count < 2) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("circular pattern", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::CircularPattern;
        f.params = {{"target", to_std(target_fid)},
                    {"axis_point", {axis_point.x, axis_point.y, axis_point.z}},
                    {"axis_dir", {axis_dir.x, axis_dir.y, axis_dir.z}},
                    {"count", count},
                    {"total_angle", total_angle}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_thread(const String& target_fid, double major_radius, double pitch,
                                    double turns, double depth, double profile_angle_deg,
                                    const Vector3& axis_point, const Vector3& axis_dir) {
    if (target_fid.is_empty() || major_radius <= 0.0 || pitch <= 0.0 || turns <= 0.0)
        return {};
    if (axis_dir.length_squared() < 1e-12f) return {};
    if (depth <= 0.0) depth = pitch * 0.6;
    if (profile_angle_deg <= 0.0) profile_angle_deg = 60.0;
    sx::EntityId fid;
    bool ok = apply_graph_edit("thread", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Thread;
        f.params = {{"target", to_std(target_fid)},
                    {"major_radius", major_radius},
                    {"pitch", pitch},
                    {"turns", turns},
                    {"depth", depth},
                    {"profile_angle_deg", profile_angle_deg},
                    {"axis_point", {axis_point.x, axis_point.y, axis_point.z}},
                    {"axis_dir", {axis_dir.x, axis_dir.y, axis_dir.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_shell(const String& target_fid, const PackedStringArray& face_ids,
                                   double thickness) {
    nlohmann::json faces = nlohmann::json::array();
    for (int i = 0; i < face_ids.size(); ++i) {
        auto ref = doc_->find_subshape(parse_id(face_ids[i]));
        if (!ref || ref->kind != sx::EntityKind::Face) {
            sx::log::error("graph_add_shell: not a face id");
            return {};
        }
        faces.push_back(to_std(face_ids[i]));
    }
    if (faces.empty()) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("shell", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Shell;
        f.params = {{"target", to_std(target_fid)}, {"faces", faces}, {"thickness", thickness}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_draft(const String& target_fid, const PackedStringArray& face_ids,
                                   double angle_deg, const Vector3& pull_dir,
                                   const Vector3& neutral_point, const Vector3& neutral_normal) {
    nlohmann::json faces = nlohmann::json::array();
    for (int i = 0; i < face_ids.size(); ++i) {
        auto ref = doc_->find_subshape(parse_id(face_ids[i]));
        if (!ref || ref->kind != sx::EntityKind::Face) {
            sx::log::error("graph_add_draft: not a face id");
            return {};
        }
        faces.push_back(to_std(face_ids[i]));
    }
    if (faces.empty()) return {};
    if (pull_dir.length_squared() < 1e-12f) return {};
    if (neutral_normal.length_squared() < 1e-12f) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("draft", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Draft;
        f.params = {{"target", to_std(target_fid)},
                    {"faces", faces},
                    {"angle_deg", angle_deg},
                    {"pull_dir", {pull_dir.x, pull_dir.y, pull_dir.z}},
                    {"neutral_point", {neutral_point.x, neutral_point.y, neutral_point.z}},
                    {"neutral_normal", {neutral_normal.x, neutral_normal.y, neutral_normal.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_helix(double profile_radius, double helix_radius, double pitch,
                                   double turns, bool left_handed, const Vector3& axis_point,
                                   const Vector3& axis_dir) {
    if (profile_radius <= 0.0 || helix_radius <= 0.0 || pitch <= 0.0 || turns <= 0.0)
        return {};
    if (axis_dir.length_squared() < 1e-12f) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("helix", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::HelixSweep;
        f.params = {{"profile_radius", profile_radius},
                    {"radius", helix_radius},
                    {"pitch", pitch},
                    {"turns", turns},
                    {"left_handed", left_handed},
                    {"axis_point", {axis_point.x, axis_point.y, axis_point.z}},
                    {"axis_dir", {axis_dir.x, axis_dir.y, axis_dir.z}}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_holes(const String& target_fid, const String& type,
                                   const PackedVector3Array& positions, const Vector3& direction,
                                   double diameter, double depth, double cb_diameter, double cb_depth,
                                   double cs_diameter, double cs_angle_deg) {
    if (diameter <= 0.0 || positions.is_empty()) return {};
    if (direction.length_squared() < 1e-12f) return {};
    std::string htype = to_std(type);
    if (htype != "simple" && htype != "counterbore" && htype != "countersink" &&
        htype != "hex")
        return {};
    nlohmann::json pos_json = nlohmann::json::array();
    for (int i = 0; i < positions.size(); ++i) {
        const Vector3& p = positions[i];
        pos_json.push_back({p.x, p.y, p.z});
    }
    sx::EntityId fid;
    bool ok = apply_graph_edit("holes", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Hole;
        f.params = {{"target", to_std(target_fid)},
                    {"type", htype},
                    {"positions", pos_json},
                    {"position", {positions[0].x, positions[0].y, positions[0].z}},
                    {"direction", {direction.x, direction.y, direction.z}},
                    {"diameter", diameter},
                    {"depth", depth},
                    {"cb_diameter", cb_diameter},
                    {"cb_depth", cb_depth},
                    {"cs_diameter", cs_diameter},
                    {"cs_angle_deg", cs_angle_deg}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_rib(const String& target_fid, const String& sketch_fid,
                                 double thickness, double height, bool flip) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("rib", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Rib;
        f.params = {{"target", to_std(target_fid)},
                    {"sketch", to_std(sketch_fid)},
                    {"thickness", thickness},
                    {"height", height},
                    {"flip", flip}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_flange(double length, double thickness, double k_factor, double radius,
                                    double width) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("flange", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Flange;
        f.params = {{"length", length},
                    {"thickness", thickness},
                    {"k_factor", k_factor},
                    {"radius", radius},
                    {"width", width},
                    {"angle_rad", 1.5707963267948966}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::graph_add_frame(const PackedVector3Array& path, double profile_w,
                                   double profile_h) {
    if (path.size() < 2) return {};
    nlohmann::json pj = nlohmann::json::array();
    for (int i = 0; i < path.size(); ++i)
        pj.push_back({path[i].x, path[i].y, path[i].z});
    sx::EntityId fid;
    bool ok = apply_graph_edit("frame", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::FrameMember;
        f.params = {{"path", pj}, {"profile_w", profile_w}, {"profile_h", profile_h}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
Array SxDocument::run_query(const String& query) const {
    Array out;
    for (const auto& h : sx::run_query(*doc_, to_std(query))) {
        Dictionary d;
        d["id"] = to_gd(h.id.str());
        d["kind"] = to_gd(h.kind);
        out.push_back(d);
    }
    return out;
}
String SxDocument::card_digest(const String& fid) const {
    const sx::Feature* f = doc_->graph().feature(parse_id(fid));
    return f ? to_gd(sx::card_digest(*f)) : String();
}
int SxDocument::apply_rule(const String& when, const String& then) {
    sx::Rule r{"ui", to_std(when), to_std(then)};
    return sx::apply_rules(doc_->graph(), {r});
}
double SxDocument::crank_slider_x(double crank, double rod, double theta) const {
    return sx::crank_slider_x(crank, rod, theta);
}
double SxDocument::sheet_flat_length(double leg1, double leg2, double thickness, double k_factor,
                                     double radius) const {
    return sx::sheet::flat_length(leg1, leg2, thickness, k_factor, radius);
}
PackedVector3Array SxDocument::cam_pocket(double x0, double y0, double x1, double y1, double depth,
                                          double stepover) const {
    auto tp = sx::cam::pocket_rect(x0, y0, x1, y1, depth, stepover);
    PackedVector3Array out;
    for (const auto& p : tp.points) out.push_back(Vector3(p[0], p[1], p[2]));
    return out;
}
String SxDocument::cam_post_gcode(const PackedVector3Array& points, double feed) const {
    sx::cam::Toolpath tp;
    tp.points.reserve(points.size());
    for (int i = 0; i < points.size(); ++i) {
        const Vector3& p = points[i];
        tp.points.push_back({p.x, p.y, p.z});
    }
    return to_gd(sx::cam::post_gcode(tp, feed));
}
double SxDocument::fea_cantilever(double force_n, double length_mm, double e_mpa, double width_mm,
                                  double thickness_mm) const {
    return sx::fea::cantilever_deflection(force_n, length_mm, e_mpa,
                                          sx::fea::rect_inertia(width_mm, thickness_mm));
}
Dictionary SxDocument::catalog_fastener(const String& designation) const {
    Dictionary d;
    auto f = sx::catalog::find_fastener(to_std(designation));
    if (!f) return d;
    d["designation"] = to_gd(f->designation);
    d["diameter"] = f->diameter_mm;
    d["length"] = f->length_mm;
    d["kind"] = to_gd(f->kind);
    return d;
}
String SxDocument::heal_report(const String& fid) const {
    const sx::Feature* f = doc_->graph().feature(parse_id(fid));
    if (f == nullptr || !f->params.contains("heal_report")) return {};
    return to_gd(f->params["heal_report"].get<std::string>());
}
String SxDocument::capture_context(const String& source_body, const String& name) {
    std::string err;
    auto id = sx::capture_context(*doc_, parse_id(source_body), to_std(name), &err);
    if (id.is_null() && !err.empty()) sx::log::warn("capture_context: " + err);
    return id.is_null() ? String() : to_gd(id.str());
}
bool SxDocument::is_context_stale(const String& context_id) const {
    return sx::is_context_stale(*doc_, parse_id(context_id));
}
bool SxDocument::update_context(const String& context_id) {
    std::string err;
    if (!sx::update_context(*doc_, parse_id(context_id), &err)) return false;
    std::string regen_err;
    return doc_->graph().regenerate(*doc_, &regen_err);
}
String SxDocument::graph_add_in_context(const String& context_id, double a, double b) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("in_context", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::InContext;
        f.params = {{"context", to_std(context_id)}, {"a", a}, {"b", b}};
        fid = doc_->graph().add(std::move(f));
        if (auto* ctx = doc_->context_mut(parse_id(context_id))) ctx->consumer_feature = fid;
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
Array SxDocument::context_list() const {
    Array out;
    for (const auto& c : doc_->contexts()) {
        Dictionary d;
        d["id"] = to_gd(c.id.str());
        d["name"] = to_gd(c.name);
        d["source_body"] = to_gd(c.source_body.str());
        d["stale"] = sx::is_context_stale(*doc_, c.id);
        d["height"] = c.height;
        out.push_back(d);
    }
    return out;
}
String SxDocument::graph_add_convert_sheet(const String& target_fid) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("convert_sheet", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::ConvertSheet;
        f.params = {{"target", to_std(target_fid)}};
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
String SxDocument::add_weld(const String& edge, const String& symbol, double size) {
    sx::CosmeticWeld w;
    w.edge = parse_id(edge);
    w.symbol = to_std(symbol);
    w.size = size;
    return to_gd(doc_->add_weld(std::move(w)).str());
}
Array SxDocument::weld_list() const {
    Array out;
    for (const auto& w : doc_->welds()) {
        Dictionary d;
        d["id"] = to_gd(w.id.str());
        d["edge"] = to_gd(w.edge.str());
        d["symbol"] = to_gd(w.symbol);
        d["size"] = w.size;
        out.push_back(d);
    }
    return out;
}
Dictionary SxDocument::diagnose_feature(const String& fid) const {
    Dictionary d;
    auto diag = sx::diagnose_failed_feature(*doc_, parse_id(fid), last_graph_error_);
    d["feature"] = to_gd(diag.feature.str());
    d["name"] = to_gd(diag.feature_name);
    d["error"] = to_gd(diag.error);
    PackedStringArray released;
    for (const auto& id : diag.released) released.push_back(to_gd(id.str()));
    d["released"] = released;
    PackedStringArray repairs;
    for (const auto& r : diag.repairs) repairs.push_back(to_gd(r));
    d["repairs"] = repairs;
    return d;
}
int SxDocument::auto_dimension() {
    for (auto it = doc_->graph().timeline().rbegin(); it != doc_->graph().timeline().rend(); ++it) {
        if (it->type == sx::FeatureType::Sketch && it->sketch)
            return sx::auto_dimension(*it->sketch);
    }
    return 0;
}
int SxDocument::add_weak_dims() {
    for (auto it = doc_->graph().timeline().rbegin(); it != doc_->graph().timeline().rend(); ++it) {
        if (it->type == sx::FeatureType::Sketch && it->sketch)
            return sx::add_weak_length_dims(*it->sketch);
    }
    return 0;
}
Array SxDocument::propose_chips() const {
    Array out;
    for (auto it = doc_->graph().timeline().rbegin(); it != doc_->graph().timeline().rend(); ++it) {
        if (it->type != sx::FeatureType::Sketch || !it->sketch) continue;
        for (const auto& c : sx::propose_on_select(*it->sketch, {})) {
            Dictionary d;
            d["verb"] = to_gd(c.verb);
            d["a"] = to_gd(c.a.str());
            d["b"] = to_gd(c.b.str());
            d["score"] = c.score;
            out.push_back(d);
        }
        break;
    }
    return out;
}
String SxDocument::graph_add_user_csink(const String& target_fid, const Vector3& pos, double diameter,
                                        double depth, double cs_diameter) {
    std::string err;
    nlohmann::json args = {{"target", to_std(target_fid)},
                           {"x", pos.x},
                           {"y", pos.y},
                           {"z", pos.z},
                           {"diameter", diameter},
                           {"depth", depth},
                           {"cs_diameter", cs_diameter}};
    auto id = sx::instantiate_user_feature(*doc_, sx::user_csink_recipe(), args, &err);
    return id.is_null() ? String() : to_gd(id.str());
}

Dictionary SxDocument::validate_custom_feature_json(const String& recipe_json) const {
    Dictionary out;
    try {
        auto j = nlohmann::json::parse(to_std(recipe_json));
        auto err = sx::validate_custom_feature(j);
        out["ok"] = err.ok;
        out["code"] = to_gd(err.code);
        out["message"] = to_gd(err.message);
        out["state"] = to_gd(err.state);
        out["arg"] = to_gd(err.arg);
        out["failed_index"] = err.failed_index;
    } catch (const std::exception& e) {
        out["ok"] = false;
        out["code"] = "feature.schema";
        out["message"] = to_gd(e.what());
        out["state"] = "";
        out["arg"] = "";
        out["failed_index"] = -1;
    }
    return out;
}

String SxDocument::dump_custom_feature_json(const String& recipe_json) const {
    try {
        auto j = nlohmann::json::parse(to_std(recipe_json));
        return to_gd(sx::dump_custom_feature(j));
    } catch (...) {
        return String();
    }
}

String SxDocument::graph_add_custom_feature(const String& recipe_json, const String& args_json) {
    std::string err;
    nlohmann::json recipe;
    nlohmann::json args = nlohmann::json::object();
    try {
        recipe = nlohmann::json::parse(to_std(recipe_json));
        if (!args_json.is_empty()) args = nlohmann::json::parse(to_std(args_json));
    } catch (const std::exception& e) {
        last_graph_error_ = e.what();
        return String();
    }
    auto id = sx::add_custom_feature_marker(*doc_, recipe, args, &err);
    if (id.is_null()) {
        last_graph_error_ = err;
        return String();
    }
    return to_gd(id.str());
}

}  // namespace sx_godot
