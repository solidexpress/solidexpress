#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>

#include <nlohmann/json.hpp>

#include "sx/gear.hpp"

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

nlohmann::json dict_to_json(const Dictionary& params) {
    nlohmann::json j = nlohmann::json::object();
    Array keys = params.keys();
    for (int i = 0; i < keys.size(); ++i) {
        const String k = keys[i];
        const Variant v = params[keys[i]];
        const std::string key = to_std(k);
        switch (v.get_type()) {
            case Variant::BOOL:
                j[key] = bool(v);
                break;
            case Variant::INT:
                j[key] = int(v);
                break;
            case Variant::FLOAT:
                j[key] = double(v);
                break;
            case Variant::STRING:
                j[key] = to_std(String(v));
                break;
            default:
                break;
        }
    }
    return j;
}

}  // namespace

Dictionary SxDocument::add_gear(const Dictionary& params) {
    Dictionary d;
    std::string err;
    sx::GearResult r;
    const auto gp = sx::gear_params_from_json(dict_to_json(params));
    if (!sx::add_gear(*doc_, gp, &r, &err)) {
        d = json_to_variant(sx::gear_json(r));
        d["ok"] = false;
        d["code"] = to_gd(r.code.empty() ? "gear.invalid_params" : r.code);
        d["message"] = to_gd(err.empty() ? r.error : err);
        last_graph_error_ = err.empty() ? r.error : err;
        return d;
    }
    last_graph_error_.clear();
    d = json_to_variant(sx::gear_json(r));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::build_planetary(const Dictionary& params) {
    Dictionary d;
    std::string err;
    sx::GearboxResult r;
    const auto gp = sx::gearbox_params_from_json(dict_to_json(params));
    if (!sx::build_planetary(*doc_, gp, &r, &err)) {
        d = json_to_variant(sx::gearbox_json(r));
        d["ok"] = false;
        d["code"] = to_gd(r.code.empty() ? "gear.invalid_params" : r.code);
        d["message"] = to_gd(err.empty() ? r.error : err);
        last_graph_error_ = err.empty() ? r.error : err;
        return d;
    }
    last_graph_error_.clear();
    d = json_to_variant(sx::gearbox_json(r));
    d["ok"] = true;
    return d;
}

Dictionary SxDocument::gearbox_dims() const { return json_to_variant(sx::gearbox_dims_json()); }

}  // namespace sx_godot
