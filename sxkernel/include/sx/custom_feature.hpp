#pragma once
// sx_custom_feature_v1: recorded CommandBus macros / library templates.
// Validation and deterministic JSON live here. Replay is CommandBus (Godot).

#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

inline constexpr const char* kCustomFeatureSchema = "sx_custom_feature_v1";

struct CustomFeatureError {
    bool ok = true;
    std::string code;
    std::string message;
    std::string state;
    std::string arg;
    int failed_index = -1;
};

struct CustomParamDef {
    std::string name;
    std::string kind;  // length|angle|count|fit_class|text|bool
    nlohmann::json default_value = nullptr;
    std::string unit;
    bool required = false;
    bool expression = false;
    std::string bind;  // optional "stepIndex.argKey" used when promoting a draft
};

struct CustomInputDef {
    std::string name;
    std::string kind = "selector";  // topo_ref|selector
    std::string query;
    bool required = true;
    std::string bind;
};

struct CustomStep {
    std::string cmd;
    nlohmann::json args = nlohmann::json::object();
};

struct CustomFeatureDef {
    std::string schema = kCustomFeatureSchema;
    std::string id;
    std::string name;
    std::string category = "general";
    std::string version = "1";
    std::string description;
    std::vector<std::string> tags;
    std::vector<CustomParamDef> params;
    std::vector<CustomInputDef> inputs;
    std::vector<CustomStep> steps;
    bool placeholder = false;
};

nlohmann::json sorted_json(const nlohmann::json& j);
std::string dump_custom_feature(const nlohmann::json& j);
std::string dump_custom_feature(const CustomFeatureDef& def);

CustomFeatureError validate_custom_feature(const nlohmann::json& j);
CustomFeatureDef parse_custom_feature(const nlohmann::json& j, CustomFeatureError* err = nullptr);

// Replace $param.x / $input.x / $profile.x. Unknown refs set err.
nlohmann::json substitute_custom_refs(const nlohmann::json& node, const nlohmann::json& params,
                                      const nlohmann::json& inputs, const nlohmann::json& profile,
                                      CustomFeatureError* err = nullptr);

// Collect "$param.name" / "$input.name" tokens from a JSON tree.
void collect_custom_refs(const nlohmann::json& node, std::vector<std::string>* params,
                         std::vector<std::string>* inputs);

// Graph marker: UserFeature with schema sx_custom_feature_v1 (apply is a no-op).
EntityId add_custom_feature_marker(Document& doc, const nlohmann::json& recipe,
                                   const nlohmann::json& instance_params,
                                   std::string* err = nullptr);

void to_json(nlohmann::json& j, const CustomFeatureDef& d);
void from_json(const nlohmann::json& j, CustomFeatureDef& d);

}  // namespace sx
