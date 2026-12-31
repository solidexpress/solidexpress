#pragma once
// Threaded pneumatic manifold: printable ports, channel graph, wall check.

#include <array>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

inline constexpr double kManifoldLengthMm = 72.0;
inline constexpr double kManifoldWidthMm = 32.0;
inline constexpr double kManifoldHeightMm = 24.0;
inline constexpr double kManifoldGalleryDiaMm = 6.0;
inline constexpr const char* kManifoldInletThread = "M10";
inline constexpr const char* kManifoldOutletThread = "M5";
inline constexpr int kManifoldOutletCount = 3;
inline constexpr double kManifoldNozzleMm = 0.4;

struct ManifoldPort {
    std::string name;
    std::string role;  // gallery | inlet | outlet
    std::string thread;
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> axis{1, 0, 0};
    double radius_mm = 3.0;
    double depth_mm = 12.0;
    std::array<double, 3> probe{0, 0, 0};
};

struct ManifoldParams {
    double length_mm = kManifoldLengthMm;
    double width_mm = kManifoldWidthMm;
    double height_mm = kManifoldHeightMm;
    double gallery_dia_mm = kManifoldGalleryDiaMm;
    std::string inlet_thread = kManifoldInletThread;
    std::string outlet_thread = kManifoldOutletThread;
    double inlet_major_mm = 0.0;   // 0 → lookup
    double inlet_pitch_mm = 0.0;
    double outlet_major_mm = 0.0;
    double outlet_pitch_mm = 0.0;
    int outlet_count = kManifoldOutletCount;
    double nozzle_mm = kManifoldNozzleMm;
    std::string clearance_fit = "snug";
    bool cut_threads = true;
    bool cut_pockets = true;
    std::string insert_size = "M3";
    std::string nut_size = "M3";
};

struct ManifoldCheck {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    bool connected = false;
    double min_wall_mm = 0.0;
    double nozzle_mm = kManifoldNozzleMm;
    double wall_limit_mm = 0.80;
    std::vector<std::string> disconnected;
    std::vector<ManifoldPort> ports;
};

struct ManifoldResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    EntityId body;
    EntityId feature;
    EntityId insert_feature;
    EntityId nut_feature;
    std::vector<ManifoldPort> ports;
    double gallery_radius_mm = 3.0;
    double gallery_wall_mm = 0.0;
    double volume = 0.0;
};

ManifoldParams manifold_params_from_json(const nlohmann::json& j);
nlohmann::json manifold_port_json(const ManifoldPort& p);
nlohmann::json manifold_result_json(const ManifoldResult& r);
nlohmann::json manifold_check_json(const ManifoldCheck& c);
nlohmann::json manifold_dims_json();

std::vector<ManifoldPort> default_manifold_ports(const ManifoldParams& p);
std::vector<ManifoldPort> ports_from_json(const nlohmann::json& j);
std::vector<ManifoldPort> ports_on_document(const Document& doc);

bool build_manifold(Document& doc, const ManifoldParams& p, ManifoldResult* out,
                    std::string* err = nullptr);

bool check_manifold_channels(const Document& doc, const EntityId& body,
                             const std::vector<ManifoldPort>& ports, double nozzle_mm,
                             ManifoldCheck* out, std::string* err = nullptr);

}  // namespace sx
