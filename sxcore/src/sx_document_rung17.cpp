#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>

#include <nlohmann/json.hpp>

#include "sx/catalog.hpp"
#include "sx/fastener_pockets.hpp"
#include "sx/manifold.hpp"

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

nlohmann::json variant_to_json(const Variant& v);

nlohmann::json dict_to_json(const Dictionary& params) {
    nlohmann::json j = nlohmann::json::object();
    Array keys = params.keys();
    for (int i = 0; i < keys.size(); ++i) {
        const String k = keys[i];
        j[to_std(k)] = variant_to_json(params[keys[i]]);
    }
    return j;
}

nlohmann::json variant_to_json(const Variant& v) {
    switch (v.get_type()) {
        case Variant::BOOL:
            return bool(v);
        case Variant::INT:
            return int(v);
        case Variant::FLOAT:
            return double(v);
        case Variant::STRING:
            return to_std(String(v));
        case Variant::ARRAY: {
            Array a = v;
            nlohmann::json out = nlohmann::json::array();
            for (int i = 0; i < a.size(); ++i) out.push_back(variant_to_json(a[i]));
            return out;
        }
        case Variant::DICTIONARY:
            return dict_to_json(v);
        case Variant::VECTOR3: {
            Vector3 p = v;
            return nlohmann::json::array({p.x, p.y, p.z});
        }
        default:
            return nullptr;
    }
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

Dictionary SxDocument::build_manifold(const Dictionary& params) {
    Dictionary d;
    std::string err;
    sx::ManifoldResult r;
    const auto gp = sx::manifold_params_from_json(dict_to_json(params));
    if (!sx::build_manifold(*doc_, gp, &r, &err)) {
        d = json_to_variant(sx::manifold_result_json(r));
        d["ok"] = false;
        d["code"] = to_gd(r.code.empty() ? "manifold.failed" : r.code);
        d["message"] = to_gd(err.empty() ? r.message : err);
        last_graph_error_ = err.empty() ? r.message : err;
        return d;
    }
    last_graph_error_.clear();
    d = json_to_variant(sx::manifold_result_json(r));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::check_manifold_channels(const Dictionary& args) {
    Dictionary d;
    std::string err;
    sx::EntityId body = parse_id(String(args.get("body", String())));
    if (body.is_null()) {
        for (const auto& id : doc_->body_ids()) {
            const sx::Body* b = doc_->body(id);
            if (b && b->name == "manifold") {
                body = id;
                break;
            }
        }
    }
    std::vector<sx::ManifoldPort> ports;
    if (args.has("ports")) ports = sx::ports_from_json(variant_to_json(args["ports"]));
    if (ports.empty()) ports = sx::ports_on_document(*doc_);
    const double nozzle = double(args.get("nozzle_mm", 0.4));
    sx::ManifoldCheck chk;
    const bool ok = sx::check_manifold_channels(*doc_, body, ports, nozzle, &chk, &err);
    d = json_to_variant(sx::manifold_check_json(chk));
    if (!ok) {
        d["ok"] = false;
        if (String(d.get("code", String())).is_empty())
            d["code"] = to_gd(chk.code.empty() ? "manifold.failed" : chk.code);
        if (String(d.get("message", String())).is_empty())
            d["message"] = to_gd(err.empty() ? chk.message : err);
        return d;
    }
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::manifold_dims() const { return json_to_variant(sx::manifold_dims_json()); }

Dictionary SxDocument::insert_heat_set_insert(const Dictionary& args) {
    sx::HeatSetRequest req;
    req.target = parse_id(String(args.get("target", String())));
    if (req.target.is_null()) {
        for (const auto& id : doc_->body_ids()) {
            const sx::Body* b = doc_->body(id);
            if (b && b->name == "manifold") {
                req.target = id;
                break;
            }
        }
        if (req.target.is_null() && !doc_->body_ids().empty()) req.target = doc_->body_ids().front();
    }
    req.size = to_std(String(args.get("size", String("M3"))));
    req.clearance_fit = to_std(String(args.get("clearance_fit", String("press"))));
    req.origin = vec3_of(args.get("origin", Variant()), req.origin);
    req.z_dir = vec3_of(args.get("z_dir", Variant()), req.z_dir);
    req.x_dir = vec3_of(args.get("x_dir", Variant()), req.x_dir);
    sx::PocketResult r;
    std::string err;
    const bool ok = sx::insert_heat_set(*doc_, req, &r, &err);
    Dictionary d = json_to_variant(sx::pocket_result_json(r));
    d["ok"] = ok;
    if (!ok) {
        d["code"] = to_gd(r.code.empty() ? "heat_set.failed" : r.code);
        d["message"] = to_gd(err.empty() ? r.message : err);
    }
    return d;
}

Dictionary SxDocument::insert_captive_nut(const Dictionary& args) {
    sx::CaptiveNutRequest req;
    req.target = parse_id(String(args.get("target", String())));
    if (req.target.is_null()) {
        for (const auto& id : doc_->body_ids()) {
            const sx::Body* b = doc_->body(id);
            if (b && b->name == "manifold") {
                req.target = id;
                break;
            }
        }
        if (req.target.is_null() && !doc_->body_ids().empty()) req.target = doc_->body_ids().front();
    }
    req.size = to_std(String(args.get("size", String("M3"))));
    req.clearance_fit = to_std(String(args.get("clearance_fit", String("slide"))));
    req.origin = vec3_of(args.get("origin", Variant()), req.origin);
    req.z_dir = vec3_of(args.get("z_dir", Variant()), req.z_dir);
    req.x_dir = vec3_of(args.get("x_dir", Variant()), req.x_dir);
    req.slot_dir = vec3_of(args.get("slot_dir", Variant()), req.slot_dir);
    sx::PocketResult r;
    std::string err;
    const bool ok = sx::insert_captive_nut(*doc_, req, &r, &err);
    Dictionary d = json_to_variant(sx::pocket_result_json(r));
    d["ok"] = ok;
    if (!ok) {
        d["code"] = to_gd(r.code.empty() ? "captive_nut.failed" : r.code);
        d["message"] = to_gd(err.empty() ? r.message : err);
    }
    return d;
}

Dictionary SxDocument::catalog_fitting(const String& id) const {
    auto f = sx::catalog::find_fitting(to_std(id));
    Dictionary d;
    if (!f) {
        d["ok"] = false;
        d["code"] = "catalog.unknown";
        return d;
    }
    d = json_to_variant(sx::catalog::fitting_json(*f));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::catalog_insert_and_mate(const Dictionary& args) {
    Dictionary d;
    std::string err;
    nlohmann::json j = dict_to_json(args);
    auto r = sx::catalog::insert_and_mate(*doc_, j, &err);
    d = json_to_variant(r);
    if (!d.get("ok", false)) {
        d["ok"] = false;
        d["code"] = to_gd(err.empty() ? "mate.incomplete" : err);
        d["message"] = to_gd(err);
    }
    return d;
}

}  // namespace sx_godot
