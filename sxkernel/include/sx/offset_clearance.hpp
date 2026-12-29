#pragma once
// Offset selected faces by a named PrinterFitProfile clearance (mm per side)
// or an explicit millimetre distance. Used by feature.offset_faces_clearance
// and DirectEdit kind offset_face.

#include <optional>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

struct OffsetClearanceRequest {
    std::vector<EntityId> faces;
    std::string fit;  // press|snug|slide|free; empty if distance_mm is set
    std::optional<double> distance_mm;
    bool inward = true;  // true = into the solid (clearance gap)
};

struct OffsetClearanceResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    std::vector<EntityId> faces;
    double distance_mm = 0.0;
    std::string fit;
    std::string unit = "mm per side";
};

OffsetClearanceResult offset_faces_clearance(Document& doc, const OffsetClearanceRequest& req);

nlohmann::json offset_clearance_json(const OffsetClearanceResult& r);

}  // namespace sx
