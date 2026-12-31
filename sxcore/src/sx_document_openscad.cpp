#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <nlohmann/json.hpp>

#include "sx/features.hpp"
#include "sx/openscad_import.hpp"
#include "sx/shape_utils.hpp"

using namespace godot;
using nlohmann::json;

namespace sx_godot {
namespace {

Variant json_to_variant(const json& j) {
    if (j.is_boolean()) return j.get<bool>();
    if (j.is_number_integer()) return static_cast<int64_t>(j.get<int64_t>());
    if (j.is_number()) return j.get<double>();
    if (j.is_string()) return to_gd(j.get<std::string>());
    if (j.is_array()) {
        Array a;
        for (const auto& x : j) a.push_back(json_to_variant(x));
        return a;
    }
    if (j.is_object()) {
        Dictionary d;
        for (auto it = j.begin(); it != j.end(); ++it) d[to_gd(it.key())] = json_to_variant(it.value());
        return d;
    }
    return Variant();
}

}  // namespace

String SxDocument::graph_add_feature(const String& type, const String& params_json,
                                     const String& name) {
    sx::EntityId fid;
    bool ok = apply_graph_edit("add " + to_std(type), [&] {
        sx::Feature f;
        try {
            f.type = sx::feature_type_from_string(to_std(type));
        } catch (...) {
            return false;
        }
        f.name = name.is_empty() ? to_std(type) : to_std(name);
        if (!params_json.is_empty()) {
            try {
                f.params = json::parse(to_std(params_json));
            } catch (...) {
                f.params = json::object();
            }
        }
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}

Dictionary SxDocument::import_openscad(const String& source, const String& path) {
    sx::OpenScadImportResult r;
    nlohmann::json before = doc_->graph().to_json();
    apply_graph_edit("import openscad", [&] {
        r = sx::import_openscad(*doc_, to_std(source), to_std(path));
        if (!r.ok) {
            doc_->set_graph(sx::FeatureGraph::from_json(before));
            std::string err;
            doc_->graph().regenerate(*doc_, &err);
            return false;
        }
        return true;
    });
    Dictionary d = json_to_variant(sx::openscad_import_to_json(r));
    return d;
}

}  // namespace sx_godot
