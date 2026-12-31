#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>

#include <nlohmann/json.hpp>

#include "sx/features.hpp"
#include "sx/print_split.hpp"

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

std::vector<sx::EntityId> ids_of(const Variant& v) {
    std::vector<sx::EntityId> out;
    if (v.get_type() == Variant::PACKED_STRING_ARRAY) {
        PackedStringArray a = v;
        for (int i = 0; i < a.size(); ++i) {
            auto id = parse_id(a[i]);
            if (!id.is_null()) out.push_back(id);
        }
        return out;
    }
    if (v.get_type() == Variant::ARRAY) {
        Array a = v;
        for (int i = 0; i < a.size(); ++i) {
            auto id = parse_id(String(a[i]));
            if (!id.is_null()) out.push_back(id);
        }
    } else if (String(v) != "") {
        auto id = parse_id(String(v));
        if (!id.is_null()) out.push_back(id);
    }
    return out;
}

sx::ConnectorSpec spec_of(const Dictionary& args) {
    sx::ConnectorSpec s;
    s.kind = to_std(String(args.get("connector", args.get("kind", String("dovetail")))));
    s.width = double(args.get("width", 12.0));
    s.depth = double(args.get("depth", 8.0));
    s.waist = double(args.get("waist", 6.0));
    s.taper = double(args.get("taper", 3.0));
    s.height = double(args.get("height", 8.0));
    s.clearance_fit = to_std(String(args.get("clearance_fit", String("snug"))));
    return s;
}

}  // namespace

Dictionary SxDocument::auto_split_for_bed(const Dictionary& args) {
    sx::AutoSplitRequest req;
    req.targets = ids_of(args.get("body", args.get("bodies", args.get("target", Variant()))));
    req.margin_mm = double(args.get("margin_mm", args.get("margin", 2.0)));
    req.connector = spec_of(args);
    sx::AutoSplitResult r;
    std::string err;
    const bool ok = sx::insert_auto_split_for_bed(*doc_, req, &r, &err);
    Dictionary d = json_to_variant(sx::auto_split_json(r));
    if (!ok) {
        d["ok"] = false;
        d["code"] = to_gd(r.code.empty() ? "print.split_failed" : r.code);
        d["message"] = to_gd(err.empty() ? r.message : err);
    }
    return d;
}

Dictionary SxDocument::split_colour_bands(const Dictionary& args) {
    sx::ColourSplitRequest req;
    req.targets = ids_of(args.get("body", args.get("bodies", args.get("target", Variant()))));
    req.bands = int(args.get("bands", args.get("count", 3)));
    req.include_flush_inlays = bool(args.get("include_flush_inlays", true));
    sx::ColourSplitResult r;
    std::string err;
    const bool ok = sx::insert_colour_bands(*doc_, req, &r, &err);
    Dictionary d = json_to_variant(sx::colour_split_json(r));
    if (!ok) {
        d["ok"] = false;
        d["code"] = to_gd(r.code.empty() ? "print.colour_split_failed" : r.code);
        d["message"] = to_gd(err.empty() ? r.message : err);
    }
    return d;
}

Dictionary SxDocument::make_printable_checklist() const {
    return json_to_variant(sx::printable_checklist_json(sx::make_printable_checklist(*doc_)));
}

Dictionary SxDocument::insert_dovetail_connector(const Dictionary& args) {
    sx::DovetailRequest req;
    req.target = parse_id(String(args.get("target", String())));
    req.mate = parse_id(String(args.get("mate", String())));
    req.spec = spec_of(args);
    req.origin = vec3_of(args.get("origin", Variant()), req.origin);
    req.normal = vec3_of(args.get("normal", Variant()), req.normal);
    req.y_dir = vec3_of(args.get("y_dir", Variant()), req.y_dir);
    sx::DovetailResult r;
    const bool ok = apply_graph_edit("dovetail", [&] {
        r.feature = sx::add_dovetail_feature(*doc_, req);
        return !r.feature.is_null();
    });
    if (ok) {
        const sx::Feature* built = doc_->graph().feature(r.feature);
        if (built) sx::fill_dovetail_result(*doc_, *built, &r);
        r.ok = built != nullptr;
    } else {
        r.ok = false;
        r.code = "dovetail.failed";
        r.message = last_graph_error_;
    }
    return json_to_variant(sx::dovetail_result_json(r));
}

}  // namespace sx_godot
