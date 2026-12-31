#pragma once
// Bed-size auto-split, parametric connectors, colour bands, printable checklist.

#include <array>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;
struct Feature;

struct ConnectorSpec {
    std::string kind = "dovetail";  // dovetail | peg | dowel | snap | threaded | none
    double width = 12.0;
    double depth = 8.0;
    double waist = 6.0;
    double taper = 3.0;
    double height = 8.0;
    std::string clearance_fit = "snug";
};

struct AutoSplitRequest {
    std::vector<EntityId> targets;  // empty → all bodies
    double margin_mm = 2.0;
    ConnectorSpec connector;
};

struct ConnectorPairInfo {
    EntityId male;
    EntityId female;
    std::string kind;
    double clearance_mm = 0.0;
    double measured_gap_mm = 0.0;
    std::array<double, 3> origin{0, 0, 0};
};

struct PieceBBox {
    EntityId id;
    std::string name;
    double dx = 0, dy = 0, dz = 0;
};

struct AutoSplitResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    std::vector<EntityId> piece_ids;
    std::vector<PieceBBox> pieces;
    std::vector<std::array<double, 6>> cut_planes;  // point xyz + normal xyz
    std::vector<ConnectorPairInfo> connectors;
    bool all_fit_bed = false;
    double bed_x = 0, bed_y = 0, bed_z = 0;
    int cut_count = 0;
};

struct ColourBandSpec {
    double z_min = 0;
    double z_max = 0;
    std::array<float, 3> color{0.66f, 0.67f, 0.70f};
    std::string material = "PLA";
};

struct ColourSplitRequest {
    std::vector<EntityId> targets;  // empty → all solids
    int bands = 3;
    std::vector<ColourBandSpec> bands_spec;
    bool include_flush_inlays = true;
};

struct ColourSplitResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    std::vector<EntityId> body_ids;
    int colour_count = 0;
    int object_count = 0;
};

struct ChecklistStep {
    std::string id;
    std::string status;  // ok | fail | warn
    std::string detail;
    std::string fix_command;
};

struct PrintableChecklist {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    std::vector<ChecklistStep> steps;
    bool fits_bed = false;
    bool wall_ok = false;
    bool overhang_ok = false;
};

struct DovetailRequest {
    EntityId target;
    EntityId mate;
    ConnectorSpec spec;
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> normal{1, 0, 0};
    std::array<double, 3> y_dir{0, 1, 0};
};

struct DovetailResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId feature;
    EntityId male;
    EntityId female;
    double clearance_mm = 0.0;
    double measured_gap_mm = 0.0;
    double volume = 0.0;
};

bool insert_auto_split_for_bed(Document& doc, const AutoSplitRequest& req, AutoSplitResult* out,
                               std::string* err = nullptr);
bool insert_colour_bands(Document& doc, const ColourSplitRequest& req, ColourSplitResult* out,
                         std::string* err = nullptr);
PrintableChecklist make_printable_checklist(const Document& doc);
bool insert_dovetail_connector(Document& doc, const DovetailRequest& req, DovetailResult* out,
                               std::string* err = nullptr);

EntityId add_dovetail_feature(Document& doc, const DovetailRequest& req);
void fill_dovetail_result(const Document& doc, const Feature& f, DovetailResult* out);

nlohmann::json auto_split_json(const AutoSplitResult& r);
nlohmann::json colour_split_json(const ColourSplitResult& r);
nlohmann::json printable_checklist_json(const PrintableChecklist& r);
nlohmann::json dovetail_result_json(const DovetailResult& r);

}  // namespace sx
