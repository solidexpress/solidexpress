#pragma once
// Split a solid by a live plane, face, or cutter body into deterministic pieces.

#include <array>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;
struct Feature;

struct SplitRequest {
    EntityId target;
    std::string cutter = "plane";  // plane | face | body
    std::array<double, 3> plane_point{0, 0, 0};
    std::array<double, 3> plane_normal{0, 0, 1};
    EntityId datum_id;
    std::string cutter_face;  // face uuid, F4 ref, or selector
    EntityId cutter_body;
    EntityId cutter_feature;
    std::string keep = "both";  // both | positive | negative
    bool keep_cutter = true;
};

struct SplitResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId feature;
    EntityId output_body;
    std::vector<EntityId> piece_ids;
    EntityId cutter_id;
    std::vector<double> volumes;
};

EntityId add_split_body_feature(Document& doc, const SplitRequest& req);
void fill_split_result(const Document& doc, const Feature& f, SplitResult* out);
bool insert_split_body(Document& doc, const SplitRequest& req, SplitResult* out,
                       std::string* err = nullptr);
bool update_split_cutter(Document& doc, const EntityId& feature, const nlohmann::json& patch,
                         SplitResult* out, std::string* err = nullptr);

nlohmann::json split_result_json(const SplitResult& r);

}  // namespace sx
