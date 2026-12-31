#pragma once
// Heat-set insert and captive-nut pockets from PrinterFitProfile clearances.

#include <array>
#include <string>
#include <vector>

#include <TopoDS_Shape.hxx>
#include <nlohmann/json.hpp>

#include "sx/ids.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

namespace sx {

class Document;
struct Feature;

struct InsertSpec {
    std::string size = "M3";  // M3 / M4 / M5
    double od_mm = 4.6;
    double length_mm = 5.8;
    double taper_deg = 8.0;
    double bolt_mm = 3.0;
};

struct NutSpec {
    std::string size = "M3";
    double af_mm = 5.5;
    double thickness_mm = 2.4;
    double bolt_mm = 3.2;
};

InsertSpec insert_spec_for(const std::string& size);
NutSpec nut_spec_for(const std::string& size);

struct HeatSetRequest {
    EntityId target;
    std::string size = "M3";
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> z_dir{0, 0, 1};
    std::array<double, 3> x_dir{1, 0, 0};
    std::string clearance_fit = "press";
};

struct CaptiveNutRequest {
    EntityId target;
    std::string size = "M3";
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> z_dir{0, 0, 1};
    std::array<double, 3> x_dir{1, 0, 0};
    std::array<double, 3> slot_dir{0, 1, 0};
    std::string clearance_fit = "slide";
};

struct PocketResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId feature;
    EntityId body;
    double clearance_mm = 0.0;
};

TopoDS_Shape heat_set_cutter(const HeatSetRequest& req, const PrinterFitProfile& profile);
TopoDS_Shape captive_nut_cutter(const CaptiveNutRequest& req, const PrinterFitProfile& profile);

bool cut_heat_set_insert(TopoDS_Shape& target, const HeatSetRequest& req,
                         const PrinterFitProfile& profile, std::string* err);
bool cut_captive_nut(TopoDS_Shape& target, const CaptiveNutRequest& req,
                     const PrinterFitProfile& profile, std::string* err);

EntityId add_heat_set_feature(Document& doc, const HeatSetRequest& req);
EntityId add_captive_nut_feature(Document& doc, const CaptiveNutRequest& req);
bool insert_heat_set(Document& doc, const HeatSetRequest& req, PocketResult* out,
                     std::string* err = nullptr);
bool insert_captive_nut(Document& doc, const CaptiveNutRequest& req, PocketResult* out,
                        std::string* err = nullptr);
nlohmann::json pocket_result_json(const PocketResult& r);

}  // namespace sx
