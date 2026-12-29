#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>

#include <nlohmann/json.hpp>

#include "sx/enclosure.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"
#include "sx/snap_tab.hpp"
#include "sx/text_feature.hpp"

using namespace godot;

namespace sx_godot {
namespace {

Variant json_to_variant(const nlohmann::json& j) {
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

std::array<double, 3> vec3_of(const Variant& v, std::array<double, 3> def = {0, 0, 0}) {
    if (v.get_type() == Variant::VECTOR3) {
        Vector3 p = v;
        return {p.x, p.y, p.z};
    }
    if (v.get_type() == Variant::ARRAY) {
        Array a = v;
        if (a.size() >= 3) return {double(a[0]), double(a[1]), double(a[2])};
    }
    return def;
}

}  // namespace

Dictionary SxDocument::insert_text(const Dictionary& args) {
    sx::TextRequest req;
    req.text = to_std(String(args.get("text", String())));
    req.mode = to_std(String(args.get("mode", String("raise"))));
    req.target = parse_id(args.get("target", String()));
    req.face = to_std(String(args.get("face", String())));
    req.height_mm = double(args.get("height", args.get("height_mm", 8.0)));
    req.depth_mm = double(args.get("depth", args.get("depth_mm", 0.8)));
    req.stroke_mm = double(args.get("stroke_mm", 0.0));
    req.origin = vec3_of(args.get("origin", Variant()), req.origin);
    req.x_dir = vec3_of(args.get("x_dir", Variant()), req.x_dir);
    req.y_dir = vec3_of(args.get("y_dir", Variant()), req.y_dir);
    req.cylinder_radius = double(args.get("cylinder_radius", 0.0));
    req.cylinder_axis = vec3_of(args.get("cylinder_axis", Variant()), req.cylinder_axis);
    req.cylinder_origin = vec3_of(args.get("cylinder_origin", Variant()), req.cylinder_origin);
    sx::TextResult r;
    if (req.text.empty()) {
        r.code = "text.empty";
        r.message = "text is empty";
        return json_to_variant(sx::text_result_json(r));
    }
    if (req.target.is_null() || (!doc_->body(req.target) && !doc_->graph().feature(req.target))) {
        r.code = "text.invalid_target";
        r.message = "invalid text target";
        return json_to_variant(sx::text_result_json(r));
    }
    const bool ok = apply_graph_edit("text", [&] {
        r.feature = sx::add_text_feature(*doc_, req);
        return !r.feature.is_null();
    });
    if (ok) {
        const sx::Feature* built = doc_->graph().feature(r.feature);
        if (built) sx::fill_text_result(*doc_, *built, &r);
        r.ok = built != nullptr;
    } else {
        r.ok = false;
        r.code = to_std(String(last_op_result_.get("code", "text.failed")));
        r.message = last_graph_error_;
    }
    return json_to_variant(sx::text_result_json(r));
}

Dictionary SxDocument::insert_snap_tab(const Dictionary& args) {
    sx::SnapTabRequest req;
    req.target = parse_id(args.get("target", String()));
    req.arm_length_mm = double(args.get("arm_length_mm", 16.0));
    req.arm_width_mm = double(args.get("arm_width_mm", 6.0));
    req.arm_thickness_mm = double(args.get("arm_thickness_mm", 1.5));
    req.hook_depth_mm = double(args.get("hook_depth_mm", 0.5));
    req.clearance_fit = to_std(String(args.get("clearance_fit", String("slide"))));
    req.origin = vec3_of(args.get("origin", Variant()), req.origin);
    req.x_dir = vec3_of(args.get("x_dir", Variant()), req.x_dir);
    req.z_dir = vec3_of(args.get("z_dir", Variant()), req.z_dir);
    sx::SnapTabResult r;
    const bool ok = apply_graph_edit("snap tab", [&] {
        r.feature = sx::add_snap_tab_feature(*doc_, req);
        return !r.feature.is_null();
    });
    if (ok) {
        const sx::Feature* built = doc_->graph().feature(r.feature);
        r.ok = built != nullptr;
        if (built) {
            r.body = built->output_body;
            if (r.body.is_null() && !req.target.is_null()) r.body = req.target;
            const sx::Body* b = doc_->body(r.body);
            r.volume = b ? sx::shape::volume(b->shape) : 0.0;
            r.ids.push_back(r.feature);
            if (!r.body.is_null()) r.ids.push_back(r.body);
        }
    } else {
        r.ok = false;
        r.code = "snap_tab.failed";
        r.message = last_graph_error_;
    }
    return json_to_variant(sx::snap_tab_result_json(r));
}

Dictionary SxDocument::insert_project_cut(const Dictionary& args) {
    sx::ProjectCutRequest req;
    req.source = parse_id(args.get("source", String()));
    req.target = parse_id(args.get("target", String()));
    req.fit = to_std(String(args.get("fit", String("slide"))));
    req.axis = vec3_of(args.get("axis", Variant()), req.axis);
    sx::ProjectCutResult r;
    std::string err;
    const bool ok = sx::insert_project_cut(*doc_, req, &r, &err);
    Dictionary d = json_to_variant(sx::project_cut_json(r));
    if (!ok) {
        d["ok"] = false;
        d["code"] = to_gd(r.code.empty() ? "project.failed" : r.code);
        d["message"] = to_gd(err.empty() ? r.message : err);
    }
    return d;
}

bool SxDocument::write_board_step(const String& path) {
    std::string err;
    return sx::write_board_step(to_std(path), &err);
}

Dictionary SxDocument::build_enclosure(const String& stage, const String& board_path) {
    sx::EnclosureResult r;
    std::string path = to_std(board_path);
    if (path.empty()) path = "/tmp/sx-rung14-board.step";
    std::string err;
    if (!sx::build_enclosure(*doc_, to_std(stage), path, &r, &err)) {
        Dictionary d = json_to_variant(sx::enclosure_result_json(r));
        d["ok"] = false;
        d["code"] = to_gd(r.code.empty() ? "enclosure.failed" : r.code);
        d["message"] = to_gd(err.empty() ? r.message : err);
        last_graph_error_ = err.empty() ? r.message : err;
        return d;
    }
    last_graph_error_.clear();
    Dictionary d = json_to_variant(sx::enclosure_result_json(r));
    d["ok"] = true;
    return d;
}

}  // namespace sx_godot
