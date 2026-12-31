#pragma once
// Cantilever snap-fit tab (Feature Library id snap_tab).

#include <array>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;
struct Feature;

struct SnapTabRequest {
    EntityId target;  // empty → new body
    double arm_length_mm = 16.0;
    double arm_width_mm = 6.0;
    double arm_thickness_mm = 1.5;
    double hook_depth_mm = 0.5;
    std::string clearance_fit = "slide";
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> x_dir{1, 0, 0};
    std::array<double, 3> z_dir{0, 0, 1};
};

struct SnapTabResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId feature;
    EntityId body;
    double volume = 0.0;
    double clearance_mm = 0.0;
};

EntityId add_snap_tab_feature(Document& doc, const SnapTabRequest& req);
bool insert_snap_tab(Document& doc, const SnapTabRequest& req, SnapTabResult* out,
                     std::string* err = nullptr);
nlohmann::json snap_tab_result_json(const SnapTabResult& r);

}  // namespace sx
