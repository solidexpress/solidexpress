#pragma once
// Live multi-part in-context references (G6). Companion to sx/xref.hpp snapshots.

#include <optional>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

struct InContextLink {
    EntityId id;
    EntityId source_body;
    EntityId consumer_feature;
    EntityId consumer_body;
    std::string source_ref;  // F4 TopoRef or selector
    std::string mode = "live";  // live | snapshot
    std::string fit;            // press|snug|slide|free; empty if offset_mm set
    std::optional<double> offset_mm;
    std::string kind = "link";  // link | lip | pad
};

void to_json(nlohmann::json& j, const InContextLink& c);
void from_json(const nlohmann::json& j, InContextLink& c);

struct InContextStatus {
    bool ok = false;
    std::string code;
    std::string message;
    EntityId id;
    EntityId source_body;
    EntityId consumer_feature;
    EntityId consumer_body;
    std::string mode;
    std::string fit;
    double clearance_mm = 0.0;
    double measured_mm = 0.0;
    bool stale = false;
    std::vector<EntityId> ids;
    std::vector<std::string> resolved_refs;
};

struct InContextLipRequest {
    EntityId source_body;
    std::string source_ref;
    std::string mode = "live";
    std::string fit = "slide";
    std::optional<double> offset_mm;
    bool inward = true;
    double lip_height_mm = 4.0;
    double lip_thickness_mm = 1.2;
};

struct InContextLipResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId feature;
    EntityId body;
    EntityId link;
    double clearance_mm = 0.0;
    double measured_mm = 0.0;
};

bool in_context_cycle(const Document& doc, const EntityId& source_body,
                      const EntityId& consumer_feature, std::vector<EntityId>* cycle = nullptr);

EntityId add_in_context_link(Document& doc, InContextLink link, std::string* err = nullptr);
InContextStatus in_context_status(const Document& doc, const EntityId& id);
bool update_in_context(Document& doc, const EntityId& id, std::string* err = nullptr);

bool insert_in_context_lip(Document& doc, const InContextLipRequest& req, InContextLipResult* out,
                           std::string* err = nullptr);

nlohmann::json in_context_status_json(const InContextStatus& s);
nlohmann::json in_context_lip_json(const InContextLipResult& r);

}  // namespace sx
