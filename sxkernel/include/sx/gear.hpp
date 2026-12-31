#pragma once
// Involute spur / herringbone gears and a print-in-place planetary assembly.
// Meshing uses F9 AKI RotToRot couplers; no second kinematics engine.

#include <string>
#include <string_view>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

inline constexpr int kGearSunTeeth = 12;
inline constexpr int kGearPlanetTeeth = 12;
inline constexpr int kGearRingTeeth = 36;
inline constexpr int kGearPlanetCount = 3;
inline constexpr double kGearModuleMm = 2.0;
inline constexpr double kGearPressureDeg = 20.0;
inline constexpr double kGearHelixDeg = 25.0;
inline constexpr double kGearHeightMm = 12.0;
inline constexpr double kGearBoreSunMm = 6.0;
inline constexpr double kGearBorePlanetMm = 5.0;

struct GearParams {
    int teeth = 16;
    double module_mm = kGearModuleMm;
    double pressure_angle_deg = kGearPressureDeg;
    double height_mm = kGearHeightMm;
    double bore_diameter_mm = 0.0;
    double helix_angle_deg = 0.0;  // 0 = spur; >0 = herringbone (mirrored helix)
    int helix_hand = 1;            // +1 = CCW with +Z on the lower half; -1 = opposite
    double backlash_mm = -1.0;     // <0 → PrinterFitProfile named fit
    double outer_radius_mm = 0.0;  // internal ring rim (0 → root + 2*module)
    std::string clearance_fit = "free";
    bool internal = false;
    std::string name = "gear";
};

struct GearboxParams {
    int z_sun = kGearSunTeeth;
    int z_planet = kGearPlanetTeeth;
    int z_ring = kGearRingTeeth;
    int num_planets = kGearPlanetCount;
    double module_mm = kGearModuleMm;
    double pressure_angle_deg = kGearPressureDeg;
    double helix_angle_deg = kGearHelixDeg;
    double height_mm = kGearHeightMm;
    double backlash_mm = -1.0;
    std::string clearance_fit = "free";
    bool carrier = true;
    double sun_bore_mm = kGearBoreSunMm;
    double planet_bore_mm = kGearBorePlanetMm;
};

struct GearSweepRow {
    double parameter = 0.0;
    double carrier_rad = 0.0;
    double sun_rad = 0.0;
    double min_clearance_mm = 0.0;
    bool clash = false;
};

struct GearResult {
    EntityId body;
    double pitch_radius_mm = 0.0;
    double tip_radius_mm = 0.0;
    double root_radius_mm = 0.0;
    double backlash_mm = 0.0;
    double volume = 0.0;
    bool herringbone = false;
    int helix_hand = 1;
    bool internal = false;
    bool ok = false;
    std::string code;
    std::string error;
};

struct GearboxResult {
    EntityId sun;
    EntityId ring;
    EntityId carrier;
    std::vector<EntityId> planets;
    EntityId inst_sun;
    EntityId inst_ring;
    EntityId inst_carrier;
    std::vector<EntityId> inst_planets;
    EntityId joint_sun;
    EntityId joint_carrier;
    std::vector<EntityId> joint_planets;
    EntityId coupler_carrier;
    std::vector<EntityId> coupler_planets;
    std::vector<GearSweepRow> sweep;
    double module_mm = kGearModuleMm;
    int z_sun = kGearSunTeeth;
    int z_planet = kGearPlanetTeeth;
    int z_ring = kGearRingTeeth;
    int num_planets = kGearPlanetCount;
    double carrier_sun_ratio = 0.0;
    double planet_sun_ratio = 0.0;
    double measured_ratio = 0.0;
    double backlash_mm = 0.0;
    double min_clearance_mm = 0.0;
    double max_overhang_slope_deg = 0.0;
    bool overhang_ok = false;
    bool interference_ok = false;
    bool ok = false;
    std::string code;
    std::string error;
};

GearParams gear_params_from_json(const nlohmann::json& j);
GearboxParams gearbox_params_from_json(const nlohmann::json& j);
nlohmann::json gear_json(const GearResult& r);
nlohmann::json gearbox_json(const GearboxResult& r);
nlohmann::json gearbox_dims_json();

bool validate_gear_params(const GearParams& p, std::string* code, std::string* err);
bool validate_planetary_ratio(int z_sun, int z_planet, int z_ring, int num_planets,
                              std::string* code, std::string* err);

double gear_pitch_radius_mm(int teeth, double module_mm);
double planetary_carrier_sun_ratio(int z_sun, int z_ring);
double planetary_planet_sun_ratio(int z_sun, int z_planet, int z_ring);

bool make_gear_solid(const GearParams& p, GearResult* out, std::string* err);
bool add_gear(Document& doc, const GearParams& p, GearResult* out, std::string* err);
bool build_planetary(Document& doc, const GearboxParams& p, GearboxResult* out, std::string* err);

}  // namespace sx
