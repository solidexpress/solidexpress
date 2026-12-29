#pragma once
// M6 Text feature: raise / cut / flush solids from a self-contained stroke font.

#include <array>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;
struct Feature;

struct TextRequest {
    std::string text;
    std::string mode = "raise";  // raise | cut | flush
    EntityId target;
    std::string face;  // uuid / F4 / selector
    double height_mm = 8.0;
    double depth_mm = 0.8;
    double stroke_mm = 0.0;  // 0 → 0.18 × height
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> x_dir{1, 0, 0};
    std::array<double, 3> y_dir{0, 1, 0};
    double cylinder_radius = 0.0;
    std::array<double, 3> cylinder_axis{0, 0, 1};
    std::array<double, 3> cylinder_origin{0, 0, 0};
};

struct TextResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId feature;
    EntityId body;
    EntityId inlay;
    double min_stroke_mm = 0.0;
    double nozzle_mm = 0.4;
    bool printable_stroke = true;
    double volume = 0.0;
};

EntityId add_text_feature(Document& doc, const TextRequest& req);
void fill_text_result(const Document& doc, const Feature& f, TextResult* out);
bool insert_text_feature(Document& doc, const TextRequest& req, TextResult* out,
                         std::string* err = nullptr);

nlohmann::json text_result_json(const TextResult& r);

// Stroke width used for `height_mm` when stroke_mm is 0.
double default_text_stroke_mm(double height_mm);

}  // namespace sx
