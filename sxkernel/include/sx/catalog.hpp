#pragma once
// In-base standard-parts catalog (Wave 4.12). Not a paid tier.

#include <array>
#include <optional>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

namespace sx {
class Document;
}

namespace sx::catalog {

struct Fastener {
    std::string designation;  // "M6x20"
    double diameter_mm = 6.0;
    double length_mm = 20.0;
    std::string kind = "hex_bolt";
};

const std::vector<Fastener>& fasteners();
std::optional<Fastener> find_fastener(const std::string& designation);

// Wave 6.5 — mechanic-tool catalog (shop tooling, not a full Toolbox).
// Provides a small in-base table so the UI can surface common drop-ins.
struct MechanicTool {
    // kind: "open_end", "hex_socket", "driver_bit", "nozzle_hex"
    std::string kind;
    // Human-readable size code (e.g., "AF10", "7mm").
    std::string designation;
    // Across-flats size for hex-based tools (mm). 0.0 when not applicable.
    double af_mm = 0.0;
    // Optional nominal size for non-AF variants (e.g., nozzle orifice).
    double size_mm = 0.0;
};

// Entire mechanic-tool table (static, in-memory).
const std::vector<MechanicTool>& mechanic_tools();
// Filtered view by kind.
std::vector<MechanicTool> mechanic_tools_of_kind(const std::string& kind);

struct MateRef {
    std::string name;  // port_axis, seat_face
    std::string kind;  // axis | plane
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> direction{0, 0, 1};
};

struct Fitting {
    std::string id;
    std::string kind;  // straight | elbow | plug
    std::string thread;
    double major_mm = 10.0;
    double hex_af_mm = 16.0;
    double length_mm = 16.0;
    std::vector<MateRef> mate_refs;
};

const std::vector<Fitting>& fittings();
std::optional<Fitting> find_fitting(const std::string& id);
nlohmann::json fitting_json(const Fitting& f);
nlohmann::json insert_and_mate(sx::Document& doc, const nlohmann::json& args, std::string* err);

}  // namespace sx::catalog
