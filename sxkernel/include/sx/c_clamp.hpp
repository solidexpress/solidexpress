#pragma once
// Rung-11 printable C-clamp: 5 parts / 6 instances, Tr12x3, screw coupler,
// bush-to-anvil distance limits. Built as kernel fixtures; Walk 11 rebuilds
// the same stages through CommandBus.

#include <array>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

inline constexpr double kClampD = 12.0;
inline constexpr double kClampPitch = 3.0;
inline constexpr double kClampD4 = 12.5;
inline constexpr double kClampD1 = 9.0;
inline constexpr double kClampAc = 0.25;
inline constexpr double kClampCouplerMmPerRev = 1.5;
inline constexpr double kClampTravelMin = 1.0;
inline constexpr double kClampTravelMax = 54.0;
inline constexpr double kClampOpeningDefault = 20.0;
inline constexpr double kClampMinWall = 1.2;
inline constexpr double kClampChamfer = 0.5;
inline constexpr int kClampThreadTurns = 2;
inline constexpr double kTipH = 4.5;
inline constexpr double kShaftH = 70.0;
inline constexpr double kHeadH = 14.0;
inline constexpr double kBushH = 8.0;
inline constexpr double kPocketH = 5.0;

inline constexpr double clamp_head_y(double opening = kClampOpeningDefault) {
    return opening + kBushH + kShaftH;
}
inline constexpr double clamp_bar_y(double opening = kClampOpeningDefault) {
    return clamp_head_y(opening) + 0.5 * kHeadH;
}

// Frame sketch / solid (mm). Extrude +Z = FRAME_Z. Anvil top at y=0.
inline constexpr double kFrameX = 56.0;
inline constexpr double kFrameY0 = -16.0;
inline constexpr double kFrameY1 = 82.0;
inline constexpr double kFrameZ = 32.0;
inline constexpr double kSpineW = 16.0;
inline constexpr double kAnvilH = 16.0;
inline constexpr double kBossH = 20.0;
inline constexpr double kBossY0 = 62.0;
inline constexpr double kAxisX = 40.0;
inline constexpr double kAxisZ = 16.0;

enum class ClampStage {
    FrameSketch = 1,
    FrameExtrude,
    BossHole,
    Screw,
    BarCap,
    Bush,
    AsmInsert,
    AsmMates,
    Print,
};

struct CClampResult {
    EntityId frame;
    EntityId screw;
    EntityId bar;
    EntityId bush;
    EntityId cap1;
    EntityId cap2;
    EntityId inst_clamp;
    EntityId inst_screw;
    EntityId inst_bar;
    EntityId inst_bush;
    EntityId inst_cap1;
    EntityId inst_cap2;
    EntityId coupler;
    EntityId travel_mate;
    EntityId rot_joint;
    EntityId slide_joint;
    std::string stage;
    std::string error;
    bool ok = false;
};

ClampStage clamp_stage_from_string(std::string_view s);
const char* to_string(ClampStage s);

bool build_c_clamp(Document& doc, ClampStage stage, CClampResult* out, std::string* err);
nlohmann::json c_clamp_json(const CClampResult& r);
nlohmann::json c_clamp_dims_json();

}  // namespace sx
