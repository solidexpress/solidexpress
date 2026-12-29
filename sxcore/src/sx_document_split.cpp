#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>

#include <nlohmann/json.hpp>

#include "sx/features.hpp"
#include "sx/in_context.hpp"
#include "sx/split_body.hpp"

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

sx::SplitRequest parse_split(const Dictionary& args) {
    sx::SplitRequest req;
    req.target = parse_id(args.get("target", String()));
    req.cutter = to_std(String(args.get("cutter", String("plane"))));
    req.plane_point = vec3_of(args.get("plane_point", Variant()), {0, 0, 0});
    req.plane_normal = vec3_of(args.get("plane_normal", Variant()), {0, 0, 1});
    req.datum_id = parse_id(args.get("datum_id", String()));
    req.cutter_face = to_std(String(args.get("cutter_face", String())));
    req.cutter_body = parse_id(args.get("cutter_body", String()));
    req.cutter_feature = parse_id(args.get("cutter_feature", String()));
    req.keep = to_std(String(args.get("keep", String("both"))));
    req.keep_cutter = bool(args.get("keep_cutter", true));
    return req;
}

nlohmann::json patch_json(const Dictionary& patch) {
    nlohmann::json j = nlohmann::json::object();
    Array keys = patch.keys();
    for (int i = 0; i < keys.size(); ++i) {
        const String k = keys[i];
        Variant v = patch[k];
        if (v.get_type() == Variant::STRING) j[to_std(k)] = to_std(String(v));
        else if (v.get_type() == Variant::BOOL) j[to_std(k)] = bool(v);
        else if (v.get_type() == Variant::FLOAT || v.get_type() == Variant::INT)
            j[to_std(k)] = double(v);
        else if (v.get_type() == Variant::VECTOR3 || v.get_type() == Variant::ARRAY)
            j[to_std(k)] = vec3_of(v);
    }
    return j;
}

}  // namespace

Dictionary SxDocument::split_body(const Dictionary& args) {
    sx::SplitResult r;
    const sx::SplitRequest req = parse_split(args);
    if (req.target.is_null() || !doc_->body(req.target)) {
        r.code = "split.target_not_found";
        r.message = "target body not found";
        if (!req.target.is_null()) r.ids.push_back(req.target);
        return json_to_variant(sx::split_result_json(r));
    }
    const bool ok = apply_graph_edit("split body", [&] {
        r.feature = sx::add_split_body_feature(*doc_, req);
        return !r.feature.is_null();
    });
    if (ok) {
        const sx::Feature* built = doc_->graph().feature(r.feature);
        r.ok = built != nullptr;
        if (built) sx::fill_split_result(*doc_, *built, &r);
        if (!r.ok) {
            r.code = "split.failed";
            r.message = "split feature missing after rebuild";
        }
    } else {
        r.ok = false;
        r.code = to_std(String(last_op_result_.get("code", "split.failed")));
        r.message = last_graph_error_;
    }
    Dictionary d = json_to_variant(sx::split_result_json(r));
    if (!ok) {
        d["ok"] = false;
        if (String(d.get("code", "")).is_empty())
            d["code"] = last_op_result_.get("code", "split.failed");
        d["message"] = last_graph_error_.empty()
                            ? String(d.get("message", "split failed"))
                            : to_gd(last_graph_error_);
        d["ids"] = last_op_result_.get("ids", PackedStringArray());
    }
    return d;
}

Dictionary SxDocument::update_split_cutter(const String& feature, const Dictionary& patch) {
    sx::SplitResult r;
    const sx::EntityId fid = parse_id(feature);
    const bool ok = apply_graph_edit("update split cutter", [&] {
        sx::Feature* f = doc_->graph().feature(fid);
        if (!f || f->type != sx::FeatureType::SplitBody) {
            r.code = "split.cutter_not_found";
            r.message = "split feature not found";
            r.ids.push_back(fid);
            return false;
        }
        nlohmann::json next = f->params;
        const nlohmann::json p = patch_json(patch);
        if (p.is_object()) {
            for (auto it = p.begin(); it != p.end(); ++it) next[it.key()] = it.value();
        }
        doc_->graph().set_params(fid, next);
        return true;
    });
    if (ok) {
        const sx::Feature* built = doc_->graph().feature(fid);
        r.ok = built != nullptr;
        if (built) sx::fill_split_result(*doc_, *built, &r);
    } else {
        r.ok = false;
        if (r.code.empty()) r.code = to_std(String(last_op_result_.get("code", "split.failed")));
        if (r.message.empty()) r.message = last_graph_error_;
    }
    Dictionary d = json_to_variant(sx::split_result_json(r));
    if (!ok) {
        d["ok"] = false;
        if (String(d.get("code", "")).is_empty())
            d["code"] = last_op_result_.get("code", "split.failed");
        d["message"] = to_gd(last_graph_error_.empty() ? r.message : last_graph_error_);
        d["ids"] = last_op_result_.get("ids", PackedStringArray());
    }
    return d;
}

Dictionary SxDocument::in_context_link(const Dictionary& args) {
    Dictionary d;
    sx::InContextLink link;
    link.source_body = parse_id(args.get("source", String()));
    link.consumer_feature = parse_id(args.get("consumer", String()));
    link.consumer_body = parse_id(args.get("consumer_body", String()));
    link.source_ref = to_std(String(args.get("source_ref", String())));
    link.mode = to_std(String(args.get("mode", String("live"))));
    link.fit = to_std(String(args.get("fit", String())));
    link.kind = "link";
    if (args.has("offset_mm")) link.offset_mm = double(args.get("offset_mm", 0.0));
    std::string err;
    std::vector<sx::EntityId> cycle;
    if (sx::in_context_cycle(*doc_, link.source_body, link.consumer_feature, &cycle) ||
        (!link.consumer_body.is_null() &&
         sx::in_context_cycle(*doc_, link.source_body, link.consumer_body, &cycle))) {
        d["ok"] = false;
        d["code"] = "in_context.cycle";
        d["message"] = "in-context dependency cycle";
        PackedStringArray ids;
        for (const auto& id : cycle) ids.push_back(to_gd(id.str()));
        d["ids"] = ids;
        return d;
    }
    const bool ok = apply_graph_edit("in-context link", [&] {
        const auto id = sx::add_in_context_link(*doc_, link, &err);
        return !id.is_null();
    });
    if (!ok) {
        d["ok"] = false;
        d["code"] = err.find("cycle") != std::string::npos ? "in_context.cycle" : "in_context.failed";
        d["message"] = to_gd(err.empty() ? last_graph_error_ : err);
        return d;
    }
    d["ok"] = true;
    d["code"] = "";
    d["message"] = "";
    d["mode"] = to_gd(link.mode);
    d["source"] = args.get("source", String());
    return d;
}

Dictionary SxDocument::in_context_lip(const Dictionary& args) {
    sx::InContextLipRequest req;
    req.source_body = parse_id(args.get("source", String()));
    req.source_ref = to_std(String(args.get("source_ref", String())));
    req.mode = to_std(String(args.get("mode", String("live"))));
    req.fit = to_std(String(args.get("fit", String("slide"))));
    if (args.has("offset_mm")) req.offset_mm = double(args.get("offset_mm", 0.0));
    req.inward = bool(args.get("inward", true));
    req.lip_height_mm = double(args.get("lip_height", 4.0));
    req.lip_thickness_mm = double(args.get("lip_thickness", 1.2));
    sx::InContextLipResult r;
    const bool ok = apply_graph_edit("in-context lip", [&] {
        return sx::insert_in_context_lip(*doc_, req, &r);
    });
    Dictionary d = json_to_variant(sx::in_context_lip_json(r));
    if (!ok && bool(d.get("ok", false))) {
        d["ok"] = false;
        d["code"] = last_op_result_.get("code", "in_context.failed");
        d["message"] = to_gd(last_graph_error_);
    }
    return d;
}

Dictionary SxDocument::in_context_status_query(const String& id) const {
    return json_to_variant(sx::in_context_status_json(sx::in_context_status(*doc_, parse_id(id))));
}

Dictionary SxDocument::in_context_update(const String& id) {
    Dictionary d;
    std::string err;
    const bool ok = apply_graph_edit("in-context update", [&] {
        return sx::update_in_context(*doc_, parse_id(id), &err);
    });
    d["ok"] = ok;
    d["code"] = ok ? "" : (err.find("cycle") != std::string::npos ? "in_context.cycle" : "in_context.failed");
    d["message"] = to_gd(err);
    if (ok) d.merge(in_context_status_query(id), true);
    return d;
}

}  // namespace sx_godot
