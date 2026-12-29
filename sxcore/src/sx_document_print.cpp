#include "sx_document.hpp"
#include "sx_document_internal.hpp"
#include "sx_sketch.hpp"

#include <godot_cpp/core/class_db.hpp>

#include <cctype>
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
#include <map>
#include <memory>
#include <optional>
#include <BRepAdaptor_Surface.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <gp_Ax2.hxx>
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
#include "sx/joints.hpp"
#include "sx/pdf.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/clearance_gauge.hpp"
#include "sx/c_clamp.hpp"
#include "sx/pliers.hpp"
#include "sx/hinge.hpp"
#include "sx/offset_clearance.hpp"
#include "sx/printable_thread.hpp"
#include "sx/query.hpp"
#include "sx/rules.hpp"
#include "sx/sheet_metal.hpp"
#include "sx/sketch3d.hpp"
#include "sx/specialized.hpp"
#include "sx/thread_standards.hpp"
#include "sx/user_feature.hpp"
#include "sx/xref.hpp"
#include "sx/materials.hpp"
#include "sx/mates.hpp"
#include "sx/measure.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/sketch_json.hpp"
#include "sx/sketch_regions.hpp"
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <nlohmann/json.hpp>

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

static Dictionary report_to_dict(const sx::PrintReport& r) {
    Dictionary d;
    d["min_wall"] = r.min_wall;
    d["overhang_area"] = r.overhang_area;
    d["height"] = r.height;
    d["bbox_x"] = r.bbox_x;
    d["bbox_y"] = r.bbox_y;
    d["fits_bed"] = r.fits_bed;
    d["wall_ok"] = r.wall_ok;
    d["overhang_ok"] = r.overhang_ok;
    d["digest"] = to_gd(r.digest);
    // Wave 6.3 paint data
    {
        PackedStringArray thin;
        for (const auto& id : r.thin_faces) thin.push_back(to_gd(id.str()));
        d["thin_faces"] = thin;
        Dictionary over_by_face;
        for (const auto& p : r.overhang_face_areas) {
            over_by_face[to_gd(p.first.str())] = p.second;
        }
        d["overhang_face_area"] = over_by_face;
        Array hits;
        for (const auto& h : r.overhang_faces) {
            Dictionary hit;
            hit["body"] = to_gd(h.body.str());
            hit["face"] = to_gd(h.face.str());
            hit["area_mm2"] = h.area_mm2;
            hit["slope_deg"] = h.slope_deg;
            hit["exemption"] = to_gd(h.exemption);
            hits.push_back(hit);
        }
        d["overhang_hits"] = hits;
        Array ex;
        for (const auto& e : r.exemptions) {
            Dictionary row;
            row["id"] = to_gd(e.id);
            row["label"] = to_gd(e.label);
            row["enabled"] = e.enabled;
            ex.push_back(row);
        }
        d["exemptions"] = ex;
    }
    d["support_area_pct"] = r.support_area_pct;
    d["overhang_face_count"] = r.overhang_face_count;
    Array walls;
    for (const auto& v : r.wall_violations) {
        Dictionary w;
        w["body"] = to_gd(v.body.str());
        w["face"] = to_gd(v.face.str());
        w["thickness_mm"] = v.thickness_mm;
        w["position"] = Vector3(v.position[0], v.position[1], v.position[2]);
        walls.push_back(w);
    }
    d["wall_violations"] = walls;
    Array beds;
    for (const auto& b : r.bed_faces) {
        Dictionary bf;
        bf["body"] = to_gd(b.body.str());
        bf["face"] = to_gd(b.face.str());
        bf["area_mm2"] = b.area_mm2;
        bf["stability"] = b.stability;
        beds.push_back(bf);
    }
    d["bed_faces"] = beds;
    Array clr;
    for (const auto& c : r.clearance) {
        Dictionary p;
        p["a"] = to_gd(c.a.str());
        p["b"] = to_gd(c.b.str());
        p["class"] = to_gd(c.cls);
        p["distance_mm"] = c.distance_mm;
        clr.push_back(p);
    }
    d["clearance"] = clr;
    return d;
}

static Variant json_to_variant(const nlohmann::json& j) {
    if (j.is_object()) {
        Dictionary d;
        for (auto it = j.begin(); it != j.end(); ++it)
            d[to_gd(it.key())] = json_to_variant(it.value());
        return d;
    }
    if (j.is_array()) {
        Array a;
        for (const auto& x : j) a.push_back(json_to_variant(x));
        return a;
    }
    if (j.is_string()) return to_gd(j.get<std::string>());
    if (j.is_boolean()) return j.get<bool>();
    if (j.is_number_integer()) return static_cast<int64_t>(j.get<int64_t>());
    if (j.is_number()) return j.get<double>();
    return Variant();
}

static Dictionary profile_to_dict(const sx::PrinterFitProfile& p) {
    return json_to_variant(sx::fit_profile_public_json(p));
}
Dictionary SxDocument::print_analyze(const String& body_id) {
    sx::EntityId id = parse_id(body_id);
    if (id.is_null() && !doc_->body_ids().empty()) id = doc_->body_ids().front();
    return report_to_dict(sx::print_analyze(*doc_, id));
}
Dictionary SxDocument::print_orient(const String& body_id) {
    sx::EntityId id = parse_id(body_id);
    if (id.is_null() && !doc_->body_ids().empty()) id = doc_->body_ids().front();
    return report_to_dict(sx::print_orient(*doc_, id));
}
void SxDocument::set_print_min_wall(double mm) {
    sx::PrintSetup s = doc_->print_setup();
    s.min_wall = mm;
    doc_->set_print_setup(s);
}
void SxDocument::set_print_setup(const Dictionary& setup) {
    sx::PrintSetup s = doc_->print_setup();
    if (setup.has("bed_x")) s.bed_x = double(setup["bed_x"]);
    if (setup.has("bed_y")) s.bed_y = double(setup["bed_y"]);
    if (setup.has("bed_z")) s.bed_z = double(setup["bed_z"]);
    if (setup.has("layer_height")) s.layer_height = double(setup["layer_height"]);
    if (setup.has("min_wall")) s.min_wall = double(setup["min_wall"]);
    if (setup.has("overhang_deg")) s.overhang_deg = double(setup["overhang_deg"]);
    if (setup.has("nozzle_mm")) {
        s.nozzle_mm = double(setup["nozzle_mm"]);
        // Default min wall tracks 3× nozzle unless the caller also set min_wall.
        if (!setup.has("min_wall") && s.nozzle_mm > 0.0) s.min_wall = 3.0 * s.nozzle_mm;
    }
    if (setup.has("material")) s.material = to_std(String(setup["material"]));
    if (setup.has("mesh_linear")) s.mesh_linear = double(setup["mesh_linear"]);
    if (setup.has("mesh_angular")) s.mesh_angular = double(setup["mesh_angular"]);
    doc_->set_print_setup(s);
}
Dictionary SxDocument::print_setup() const {
    const sx::PrintSetup& s = doc_->print_setup();
    Dictionary d;
    d["bed_x"] = s.bed_x;
    d["bed_y"] = s.bed_y;
    d["bed_z"] = s.bed_z;
    d["layer_height"] = s.layer_height;
    d["min_wall"] = s.min_wall;
    d["overhang_deg"] = s.overhang_deg;
    d["nozzle_mm"] = s.nozzle_mm;
    d["material"] = to_gd(s.material);
    d["mesh_linear"] = s.mesh_linear;
    d["mesh_angular"] = s.mesh_angular;
    PackedFloat64Array rot;
    rot.resize(9);
    for (int i = 0; i < 9; ++i) rot[i] = s.rot[static_cast<size_t>(i)];
    d["rot"] = rot;
    return d;
}
Array SxDocument::thread_table() const {
    Array out;
    for (const auto& t : sx::thread_table()) {
        Dictionary d;
        d["designation"] = to_gd(t.designation);
        d["major_diameter_mm"] = t.major_diameter_mm;
        d["pitch_mm"] = t.pitch_mm;
        d["minor_diameter_mm"] = t.minor_diameter_mm();
        d["thread_depth_mm"] = t.thread_depth_mm();
        out.push_back(d);
    }
    return out;
}
Dictionary SxDocument::thread_spec(const String& designation) const {
    Dictionary d;
    auto spec = sx::find_thread(to_std(designation));
    if (!spec) return d;
    d["designation"] = to_gd(spec->designation);
    d["major_diameter_mm"] = spec->major_diameter_mm;
    d["pitch_mm"] = spec->pitch_mm;
    d["minor_diameter_mm"] = spec->minor_diameter_mm();
    d["thread_depth_mm"] = spec->thread_depth_mm();
    d["form"] = spec->form == sx::ThreadForm::Trapezoidal ? "trapezoidal" : "iso60";
    d["included_angle_deg"] = spec->included_angle_deg;
    d["nut_major_mm"] = spec->nut_major_mm;
    d["nut_minor_mm"] = spec->nut_minor_mm;
    d["crest_clearance_mm"] = spec->crest_clearance_mm;
    return d;
}
bool SxDocument::export_3mf(const String& path) {
    std::string err;
    const bool ok = sx::interop::export_3mf(*doc_, to_std(path), &err);
    last_export_error_ = ok ? std::string() : err;
    return ok;
}
bool SxDocument::export_3mf_for_body(const String& body_id, const String& path) {
    std::string err;
    const bool ok = sx::interop::export_3mf_for_body(*doc_, parse_id(body_id), to_std(path), &err);
    last_export_error_ = ok ? std::string() : err;
    return ok;
}
String SxDocument::last_export_error() const {
    return to_gd(last_export_error_);
}

Array SxDocument::list_fit_profiles() const {
    Array out;
    for (const auto& p : doc_->fit_profiles()) out.push_back(profile_to_dict(p));
    return out;
}
Dictionary SxDocument::get_fit_profile(const String& id) const {
    const std::string want = to_std(id);
    if (want.empty()) return profile_to_dict(doc_->active_fit_profile());
    for (const auto& p : doc_->fit_profiles()) {
        if (p.id == want) return profile_to_dict(p);
    }
    return {};
}
bool SxDocument::set_fit_profile(const Dictionary& profile) {
    const bool has_id = profile.has("id");
    const String only_id = has_id ? String(profile["id"]) : String();
    const Array pkeys = profile.keys();
    const int keys = pkeys.size();
    const bool activate_only =
        has_id && !only_id.is_empty() &&
        (keys == 1 || (keys == 2 && profile.has("activate")));
    if (activate_only) {
        return doc_->set_active_fit_profile(to_std(only_id), true);
    }
    sx::PrinterFitProfile p = doc_->active_fit_profile();
    auto str = [&](const char* k) -> std::string {
        if (!profile.has(k)) return {};
        return to_std(String(profile[k]));
    };
    auto num = [&](const char* k, double& dst) {
        if (profile.has(k)) dst = double(profile[k]);
    };
    if (profile.has("id")) p.id = str("id");
    if (profile.has("printer")) p.printer = str("printer");
    if (profile.has("filament")) p.filament = str("filament");
    if (profile.has("label")) p.label = str("label");
    num("press_mm", p.press_mm);
    num("snug_mm", p.snug_mm);
    num("slide_mm", p.slide_mm);
    num("free_mm", p.free_mm);
    num("press", p.press_mm);
    num("snug", p.snug_mm);
    num("slide", p.slide_mm);
    num("free", p.free_mm);
    num("hole_compensation_mm", p.hole_compensation_mm);
    num("first_layer_chamfer_mm", p.first_layer_chamfer_mm);
    num("overhang_limit_deg", p.overhang_limit_deg);
    num("max_bridge_mm", p.max_bridge_mm);
    num("min_wall_mm", p.min_wall_mm);
    num("nozzle_mm", p.nozzle_mm);
    num("layer_height_mm", p.layer_height_mm);
    if (profile.has("fits_per_side_mm") && profile["fits_per_side_mm"].get_type() == Variant::DICTIONARY) {
        Dictionary f = profile["fits_per_side_mm"];
        if (f.has("press")) p.press_mm = double(f["press"]);
        if (f.has("snug")) p.snug_mm = double(f["snug"]);
        if (f.has("slide")) p.slide_mm = double(f["slide"]);
        if (f.has("free")) p.free_mm = double(f["free"]);
    }
    if (profile.has("activate") && bool(profile["activate"]) == false) {
        return doc_->upsert_fit_profile(p, false);
    }
    if (!p.id.empty() && p.id != doc_->active_fit_profile_id()) {
        doc_->upsert_fit_profile(p, false);
        return doc_->set_active_fit_profile(p.id, true);
    }
    return doc_->upsert_fit_profile(p, true);
}
Dictionary SxDocument::print_check_overhangs(double overhang_deg) {
    auto r = sx::print_check_overhangs(*doc_, overhang_deg);
    return report_to_dict(r);
}
Dictionary SxDocument::print_check_min_wall(double min_wall_mm) {
    return report_to_dict(sx::print_check_min_wall(*doc_, min_wall_mm));
}
Array SxDocument::print_detect_bed_faces() const {
    Array out;
    for (const auto& b : sx::print_detect_bed_faces(*doc_)) {
        Dictionary d;
        d["body"] = to_gd(b.body.str());
        d["face"] = to_gd(b.face.str());
        d["area_mm2"] = b.area_mm2;
        d["stability"] = b.stability;
        d["normal"] = Vector3(b.normal[0], b.normal[1], b.normal[2]);
        d["centroid"] = Vector3(b.centroid[0], b.centroid[1], b.centroid[2]);
        out.push_back(d);
    }
    return out;
}
Array SxDocument::print_check_clearance() const {
    Array out;
    for (const auto& c : sx::print_check_clearance(*doc_)) {
        Dictionary d;
        d["a"] = to_gd(c.a.str());
        d["b"] = to_gd(c.b.str());
        d["class"] = to_gd(c.cls);
        d["distance_mm"] = c.distance_mm;
        d["point_a"] = Vector3(c.point_a[0], c.point_a[1], c.point_a[2]);
        d["point_b"] = Vector3(c.point_b[0], c.point_b[1], c.point_b[2]);
        d["face_a"] = to_gd(c.face_a.is_null() ? "" : c.face_a.str());
        d["face_b"] = to_gd(c.face_b.is_null() ? "" : c.face_b.str());
        out.push_back(d);
    }
    return out;
}
Dictionary SxDocument::generate_clearance_gauge(const Dictionary& spec) {
    nlohmann::json j = nlohmann::json::object();
    auto num = [&](const char* k) {
        if (spec.has(k)) j[k] = double(spec[k]);
    };
    num("plug_radius_mm");
    num("plate_height_mm");
    num("pitch_mm");
    num("plate_margin_mm");
    num("plate_depth_mm");
    num("coupon_nominal_mm");
    if (spec.has("include_coupon")) j["include_coupon"] = bool(spec["include_coupon"]);
    if (spec.has("coupon_fit")) j["coupon_fit"] = to_std(String(spec["coupon_fit"]));
    if (spec.has("gaps_mm") && spec["gaps_mm"].get_type() == Variant::ARRAY) {
        nlohmann::json gaps = nlohmann::json::array();
        Array a = spec["gaps_mm"];
        for (int i = 0; i < a.size(); ++i) gaps.push_back(double(a[i]));
        j["gaps_mm"] = gaps;
    }
    sx::ClearanceGaugeSpec s = sx::parse_gauge_spec(j);
    sx::ClearanceGaugeResult r;
    std::string err;
    Dictionary d;
    if (!sx::insert_clearance_gauge(*doc_, s, &r, &err)) {
        d["ok"] = false;
        d["message"] = to_gd(err);
        last_graph_error_ = err;
        return d;
    }
    last_graph_error_.clear();
    sx::measure_gauge_gaps(*doc_, &r);
    d = json_to_variant(sx::gauge_result_json(r));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::measure_gauge_gaps() {
    sx::ClearanceGaugeResult r;
    for (const auto& f : doc_->graph().timeline()) {
        if (f.type != sx::FeatureType::ClearanceGauge) continue;
        r.feature = f.id;
        r.base = f.output_body;
        auto gaps = sx::parse_gauge_spec(f.params).gaps_mm;
        for (size_t i = 0; i < f.output_bodies.size() && i < gaps.size(); ++i) {
            sx::GaugeStation st;
            st.gap_mm = gaps[i];
            st.plug = f.output_bodies[i];
            r.stations.push_back(st);
        }
        break;
    }
    Dictionary d;
    if (r.base.is_null()) {
        d["ok"] = false;
        d["message"] = "no clearance gauge";
        d["code"] = "gauge.missing";
        return d;
    }
    const bool ok = sx::measure_gauge_gaps(*doc_, &r);
    d = json_to_variant(sx::gauge_result_json(r));
    d["ok"] = ok;
    return d;
}

Dictionary SxDocument::calibrate_fit_profile(const Dictionary& args) {
    Dictionary d;
    sx::FitCalibration cal;
    if (args.has("phrase") || args.has("text") || args.has("freed")) {
        String phrase;
        if (args.has("phrase")) phrase = String(args["phrase"]);
        else if (args.has("text")) phrase = String(args["text"]);
        else phrase = String(args["freed"]);
        cal = sx::parse_fit_calibration(to_std(phrase));
    } else if (args.has("freed_gap_mm")) {
        cal = sx::calibration_from_freed_gap(double(args["freed_gap_mm"]));
    } else if (args.has("freed_gaps") && args["freed_gaps"].get_type() == Variant::ARRAY) {
        std::string phrase;
        Array a = args["freed_gaps"];
        for (int i = 0; i < a.size(); ++i) {
            if (i) phrase.push_back(' ');
            phrase += std::to_string(double(a[i]));
        }
        phrase += " freed";
        cal = sx::parse_fit_calibration(phrase);
    } else {
        d["ok"] = false;
        d["code"] = "calibrate.incomplete";
        d["message"] = "need phrase or freed_gap_mm";
        return d;
    }
    if (!cal.ok) {
        d["ok"] = false;
        d["code"] = "calibrate.invalid";
        d["message"] = to_gd(cal.error);
        return d;
    }
    sx::PrinterFitProfile p = doc_->active_fit_profile();
    sx::apply_calibration(p, cal);
    if (!doc_->upsert_fit_profile(p, true)) {
        d["ok"] = false;
        d["code"] = "calibrate.failed";
        d["message"] = "could not update fit profile";
        return d;
    }
    d = profile_to_dict(doc_->active_fit_profile());
    d["ok"] = true;
    d["calibration"] = json_to_variant(sx::calibration_json(cal));
    return d;
}

bool SxDocument::print_set_orientation(const Variant& rot_or_face) {
    if (rot_or_face.get_type() == Variant::STRING) {
        return sx::print_set_orientation_face(*doc_, parse_id(String(rot_or_face)));
    }
    std::array<double, 9> rot{};
    if (rot_or_face.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
        PackedFloat64Array a = rot_or_face;
        if (a.size() < 9) return false;
        for (int i = 0; i < 9; ++i) rot[static_cast<size_t>(i)] = a[i];
        return sx::print_set_orientation_rot(*doc_, rot);
    }
    if (rot_or_face.get_type() == Variant::ARRAY) {
        Array a = rot_or_face;
        if (a.size() < 9) return false;
        for (int i = 0; i < 9; ++i) rot[static_cast<size_t>(i)] = double(a[i]);
        return sx::print_set_orientation_rot(*doc_, rot);
    }
    return false;
}

Dictionary SxDocument::build_c_clamp(const String& stage) {
    Dictionary d;
    std::string err;
    sx::CClampResult r;
    const auto st = sx::clamp_stage_from_string(to_std(stage));
    if (!sx::build_c_clamp(*doc_, st, &r, &err)) {
        d["ok"] = false;
        d["code"] = "clamp.failed";
        d["message"] = to_gd(err.empty() ? r.error : err);
        d["stage"] = to_gd(r.stage);
        last_graph_error_ = err.empty() ? r.error : err;
        return d;
    }
    last_graph_error_.clear();
    d = json_to_variant(sx::c_clamp_json(r));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::c_clamp_dims() const {
    return json_to_variant(sx::c_clamp_dims_json());
}

Dictionary SxDocument::build_pliers(const String& stage) {
    Dictionary d;
    std::string err;
    sx::PliersResult r;
    const auto st = sx::pliers_stage_from_string(to_std(stage));
    if (!sx::build_pliers(*doc_, st, &r, &err)) {
        d["ok"] = false;
        d["code"] = "pliers.failed";
        d["message"] = to_gd(err.empty() ? r.error : err);
        d["stage"] = to_gd(r.stage);
        last_graph_error_ = err.empty() ? r.error : err;
        return d;
    }
    last_graph_error_.clear();
    d = json_to_variant(sx::pliers_json(r));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::pliers_dims() const {
    return json_to_variant(sx::pliers_dims_json());
}

Dictionary SxDocument::pliers_fine_detail(double nozzle_mm) const {
    return json_to_variant(sx::pliers_fine_detail_json(nozzle_mm));
}

Dictionary SxDocument::add_printable_thread(const Dictionary& params) {
    Dictionary d;
    const String target = params.get("target", String());
    const sx::EntityId raw = parse_id(target);
    sx::EntityId target_fid;
    if (doc_->graph().feature(raw) != nullptr) {
        target_fid = raw;
    } else if (doc_->body(raw) != nullptr) {
        for (const auto& f : doc_->graph().timeline()) {
            if (f.output_body == raw) target_fid = f.id;
        }
    }
    if (target_fid.is_null()) {
        d["ok"] = false;
        d["code"] = "thread.target";
        d["message"] = "missing target body or feature on the timeline";
        return d;
    }
    Vector3 ap = params.get("axis_point", Vector3());
    Vector3 ad = params.get("axis_dir", Vector3(0, 0, 1));
    if (ad.length_squared() < 1e-12f) ad = Vector3(0, 0, 1);
    String des = params.get("designation", String("Tr12x3"));
    const bool internal = bool(params.get("internal", false));
    String form = params.get("form", String("trapezoidal"));
    nlohmann::json jp = {{"target", target_fid.str()},
                         {"printable", true},
                         {"internal", internal},
                         {"designation", to_std(des)},
                         {"form", to_std(form)},
                         {"major_radius", double(params.get("major_diameter_mm", 12.0)) * 0.5},
                         {"pitch", double(params.get("pitch_mm", 3.0))},
                         {"turns", double(params.get("turns", 4.0))},
                         {"chamfer_mm", double(params.get("chamfer_mm", 0.5))},
                         {"bed_flats", bool(params.get("bed_flats", false))},
                         {"axis_point", {ap.x, ap.y, ap.z}},
                         {"axis_dir", {ad.x, ad.y, ad.z}},
                         {"profile_angle_deg", (form == "iso60" || form == "iso") ? 60.0 : 30.0}};
    if (params.has("fit")) jp["fit"] = to_std(String(params["fit"]));
    sx::EntityId fid;
    bool ok = apply_graph_edit("thread", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Thread;
        f.params = std::move(jp);
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    if (!ok) {
        d["ok"] = false;
        d["code"] = "thread.failed";
        d["message"] = to_gd(last_graph_error_);
        return d;
    }
    d["ok"] = true;
    d["id"] = to_gd(fid.str());
    d["body"] = target;
    return d;
}

PackedStringArray SxDocument::print_bed_edges() const {
    PackedStringArray out;
    for (const auto& id : sx::print_bed_edges(*doc_)) out.append(to_gd(id.str()));
    return out;
}

Dictionary SxDocument::print_bed_edge_chamfer(double distance) {
    Dictionary d;
    auto edges = sx::print_bed_edges(*doc_);
    if (edges.empty()) {
        d["ok"] = false;
        d["code"] = "bed_edge.none";
        d["message"] = "no bed edges";
        d["ids"] = PackedStringArray();
        d["distance_mm"] = 0.0;
        return d;
    }
    double dist = distance;
    if (dist < 0.0) dist = doc_->active_fit_profile().first_layer_chamfer_mm;
    std::map<std::string, std::vector<sx::EntityId>> by_body;
    for (const auto& e : edges) {
        auto own = doc_->owning_body(e);
        if (!own) continue;
        by_body[own->str()].push_back(e);
    }
    PackedStringArray ids;
    for (const auto& e : edges) ids.append(to_gd(e.str()));
    int applied = 0;
    std::string last_err;
    PackedStringArray applied_ids;
    for (auto& [bid, eds] : by_body) {
        for (const auto& e : eds) {
            try {
                stack_.push(*doc_, std::make_unique<sx::ChamferCommand>(
                                       std::vector<sx::EntityId>{e}, dist));
                applied_ids.append(to_gd(e.str()));
                ++applied;
            } catch (const std::exception& ex) {
                last_err = ex.what();
            }
        }
    }
    if (applied < 1) {
        d["ok"] = false;
        d["code"] = "chamfer.failed";
        d["message"] = to_gd(last_err.empty() ? "chamfer failed" : last_err);
        d["ids"] = ids;
        d["distance_mm"] = dist;
        return d;
    }
    ids = applied_ids;
    d["ok"] = true;
    d["code"] = "";
    d["message"] = "";
    d["ids"] = ids;
    d["edges"] = ids;
    d["distance_mm"] = dist;
    return d;
}

Dictionary SxDocument::offset_faces_clearance(const PackedStringArray& faces, const String& fit,
                                              double distance_mm) {
    sx::OffsetClearanceRequest req;
    req.faces = parse_ids(faces);
    req.fit = to_std(fit);
    if (distance_mm >= 0.0 && req.fit.empty()) req.distance_mm = distance_mm;
    auto r = sx::offset_faces_clearance(*doc_, req);
    Dictionary d = json_to_variant(sx::offset_clearance_json(r));
    return d;
}

Dictionary SxDocument::build_hinge(const String& stage, const Dictionary& params) {
    Dictionary d;
    std::string err;
    sx::HingeResult r;
    nlohmann::json j = nlohmann::json::object();
    auto copy_num = [&](const char* k) {
        if (params.has(k)) j[k] = double(params[k]);
    };
    copy_num("leaf_length_mm");
    copy_num("leaf_width_mm");
    copy_num("leaf_thickness_mm");
    copy_num("knuckle_radius_mm");
    copy_num("cone_angle_deg");
    copy_num("fillet_mm");
    copy_num("bed_chamfer_mm");
    if (params.has("knuckle_count")) j["knuckle_count"] = int(params["knuckle_count"]);
    if (params.has("leaf_fit")) j["leaf_fit"] = to_std(String(params["leaf_fit"]));
    if (params.has("cone_fit")) j["cone_fit"] = to_std(String(params["cone_fit"]));
    const auto st = sx::hinge_stage_from_string(to_std(stage));
    const auto hp = sx::hinge_params_from_json(j);
    if (!sx::build_hinge(*doc_, st, hp, &r, &err)) {
        d["ok"] = false;
        d["code"] = "hinge.failed";
        d["message"] = to_gd(err.empty() ? r.error : err);
        d["stage"] = to_gd(r.stage);
        last_graph_error_ = err.empty() ? r.error : err;
        return d;
    }
    last_graph_error_.clear();
    d = json_to_variant(sx::hinge_json(r));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::hinge_dims() const {
    return json_to_variant(sx::hinge_dims_json());
}

}  // namespace sx_godot
