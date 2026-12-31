#pragma once
// Rung-14 snap-fit enclosure helpers: synthetic board STEP, port cut, staged build.

#include <array>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

inline constexpr double kBoardW = 60.0;
inline constexpr double kBoardD = 40.0;
inline constexpr double kBoardT = 1.6;
inline constexpr double kUsbW = 9.0;
inline constexpr double kUsbD = 3.2;
inline constexpr double kUsbH = 3.2;
inline constexpr double kUsbX0 = 25.5;
inline constexpr double kUsbY0 = -3.2;
inline constexpr double kWallMm = 2.0;
inline constexpr double kEncOx = -4.0;
inline constexpr double kEncOy = -6.0;
inline constexpr double kEncOz = -2.0;
inline constexpr double kEncW = 68.0;
inline constexpr double kEncD = 50.0;
inline constexpr double kEncH = 16.0;
inline constexpr double kSplitZ = 6.0;

bool write_board_step(const std::string& path, std::string* err = nullptr);

struct ProjectCutRequest {
    EntityId source;
    EntityId target;
    std::string fit = "slide";
    std::array<double, 3> axis{0, -1, 0};
};

struct ProjectCutResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId feature;
    EntityId body;
    std::array<double, 3> port_min{};
    std::array<double, 3> port_max{};
    std::array<double, 3> cut_min{};
    std::array<double, 3> cut_max{};
    double clearance_mm = 0.0;
};

bool insert_project_cut(Document& doc, const ProjectCutRequest& req, ProjectCutResult* out,
                        std::string* err = nullptr);
nlohmann::json project_cut_json(const ProjectCutResult& r);

struct EnclosureResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::string stage;
    EntityId board;
    EntityId enclosure;
    EntityId base;
    EntityId lid;
    EntityId lip;
    EntityId snap;
    EntityId text;
    EntityId inlay;
    double lip_gap_mm = 0.0;
    double lip_clearance_mm = 0.0;
    double min_stroke_mm = 0.0;
    double nozzle_mm = 0.4;
    bool printable_stroke = true;
    double cantilever_force_n = 0.0;
    double cantilever_defl_mm = 0.0;
    double cantilever_stress_mpa = 0.0;
    double cantilever_strain = 0.0;
    double safety_factor = 0.0;
    std::vector<EntityId> ids;
};

bool build_enclosure(Document& doc, const std::string& stage, const std::string& board_step_path,
                     EnclosureResult* out, std::string* err = nullptr);
nlohmann::json enclosure_result_json(const EnclosureResult& r);

}  // namespace sx
