#pragma once
// Feature history graph: the parametric timeline. Features are data-driven
// (type + JSON params + optional embedded Sketch) so they serialize cleanly
// and an AI backend can read/write them as plain structured data.
//
// Regeneration (v0): replay the timeline in order, rebuilding all
// graph-owned bodies. Body ids stay stable via Feature::output_body.
// Subshape ids are re-matched positionally when the topology count is
// unchanged (naming v0.5); the topological naming service (plan task 3.2)
// upgrades this matching behind the same interface.

#include <nlohmann/json.hpp>

#include <map>
#include <memory>
#include <string>
#include <vector>

#include "features/cue_memory.h"
#include "sx/ids.hpp"
#include "sx/result.hpp"
#include "sx/sketch.hpp"
#include "sx/variables.hpp"

namespace sx {

class Document;

enum class FeatureType {
    Primitive,  // params: {kind: "box|cylinder|sphere|cone|torus", a, b, c,
                //          origin: [x,y,z], optional z_dir/x_dir: [x,y,z]}
    Sketch,     // embedded sketch; no geometry output
    Extrude,    // params: {sketch, distance, symmetric, end: "blind|through_all|to_face|to_next|symmetric",
                //          op: "new|fuse|cut", target, optional to_face: <face uuid>}
    Revolve,    // params: {sketch, axis_point: [u,v], axis_dir: [u,v], angle, op, target}
    Boolean,    // params: {op: "fuse|cut|common", target: <fid>, tool: <fid>}
    Fillet,     // params: {target, radius, optional radius2 (variable), edges: [1-based]}
    Chamfer,    // params: {target: <fid>, distance, edges: [...]}
    Hole,       // params: {target: <fid>, type: "simple|counterbore|countersink",
                //          position: [x,y,z], direction: [x,y,z], diameter, depth
                //          (<=0 = through-all), cb_diameter, cb_depth,
                //          cs_diameter, cs_angle_deg}
    Mirror,     // params: {target: <fid>, plane_point: [x,y,z], plane_normal: [x,y,z]}
    LinearPattern,   // params: {target, direction: [x,y,z], spacing, count}
    CircularPattern, // params: {target, axis_point, axis_dir, count, total_angle}
    Shell,      // params: {target, faces: [1-based face indices], thickness}
    Offset,     // params: {target, offset}
    Draft,      // params: {target, faces: [uuid|index], angle_deg, pull_dir, neutral_point, neutral_normal}
    Sweep,      // params: {sketch: <fid>, path: [[x,y,z], ...] OR path_feature: <fid>}
    Loft,       // params: {sketches: [<fid>, ...], ruled: bool}
    Path,       // params: {sketches: [<fid>, ...], mode: "join_endpoints|bridge_spline|composite",
                //          path: [[x,y,z], ...] rebuilt on regenerate}
                // No solid output — consumed by Sweep via path_feature.
    HelixSweep, // params: {profile_radius (default 1), axis_point: [x,y,z],
                //          axis_dir: [x,y,z], radius, pitch, turns,
                //          left_handed: bool}
    Thread,     // params: {target: <fid>, axis_point: [x,y,z],
                //          axis_dir: [x,y,z], major_radius, pitch, turns,
                //          depth (default pitch*0.6),
                //          profile_angle_deg (default 60)}
                // Cuts a triangular thread form (external) from target body.
    ImportStep, // params: {path: string, index: int (default 0),
                //          scale: double (default 1.0, uniform via gp_Trsf)}
                // BASE feature: file is re-read on regenerate (document dep).
    ImportStl,  // params: {path: string, scale: double (default 1.0)}
                // BASE feature: mesh import as a single body; re-read on regen.
    DirectEdit, // params: {target: <fid>, kind: "push_pull|move_face|offset_face|delete_face",
                //          face: <face uuid> OR face_index: int,
                //          distance, direction: [x,y,z]}
    Rib,        // params: {target, thickness, height, origin, direction}
    Thicken,    // params: {target, offset}
    Wrap,       // params: {target, sketch, depth}
    Flange,     // params: {target, length, thickness, k_factor, radius, angle_rad}
    Knit,       // params: {targets: [fid, ...]} — fuse listed bodies
    ReplaceFace,// params: {target, face_index, offset}
    FrameMember,// params: {path: [[x,y,z],...], profile_w, profile_h}
    InContext,  // params: {context: <id>, a, b} — height from the snapshot
                //          or {kind: "lip"|"link", source, mode, fit, …}
    ConvertSheet,// params: {target} — tag a thin solid as sheet metal
    UserFeature,// params: {recipe, steps: [...], plus recipe args}
    Weld,       // params: {edge, symbol, size} — cosmetic, no solid output
    Sketch3D,   // params: {points: [[x,y,z],...]} — feeds Path / Sweep
    Datum,      // params: {kind: "plane|axis|point", datum_id, origin/normal or point/direction or position}
    ClearanceGauge,  // params: {gaps_mm, plug_radius_mm, plate_height_mm, pitch_mm}
                     // output_body = base plate; output_bodies = plugs (one per gap)
    SplitBody,  // params: {target, cutter: plane|face|body, keep, keep_cutter}
                // output_body = primary piece; output_bodies = remaining pieces
    Text,       // params: {text, mode: raise|cut|flush, target, height, depth,
                //          stroke_mm, origin, x_dir, y_dir, face,
                //          cylinder_radius, cylinder_axis}
                // raise/cut modify target; flush output_body = inlay
    IfBlock,    // params: {condition: formula, then_steps: [...], else_steps?: [...]}
                // output_body = combined result of the taken branch
    ForBlock,   // params: {var, start, step, end} OR {var, list: [...]},
                //          combine: union|cut_compound|separate_bodies,
                //          steps: [child features], cap 1000
    Transform,  // params: {matrix: 16-float row-major 4x4, target? | steps?}
    Hull,       // params: {dim: "2d"|"3d", targets?: [fid], steps?: [...]}
    Polyhedron, // params: {vertices: [[x,y,z],...], faces: [[i,j,k],...]}
    RegionBoolean, // 2D union|difference|intersection|offset on planar faces
                   // params: {op, targets?: [fid], steps?: [...],
                   //          r?: offset radius, delta?: offset delta}
};

// True when this feature mints output_body (or would, given current params).
bool feature_creates_body(const Feature& f);

const char* to_string(FeatureType t);
FeatureType feature_type_from_string(const std::string& s);

struct Feature {
    EntityId id;
    std::string name;
    FeatureType type = FeatureType::Primitive;
    bool suppressed = false;
    nlohmann::json params;
    std::shared_ptr<Sketch> sketch;  // only for FeatureType::Sketch
    // Stable id of the body this feature creates (Primitive, ImportStep,
    // ImportStl, new-body Extrude/Revolve, Mirror, Sweep, Loft, HelixSweep). Null for
    // sketches and modifying features.
    EntityId output_body;
    // Stable ids of additional bodies created by pattern features
    // (count-1 copies). Empty for all other types.
    std::vector<EntityId> output_bodies;
};

struct FeatureTypeInfo {
    FeatureType type;
    const char* name;
    bool (*creates_body)(const Feature&);
};

extern const FeatureTypeInfo kFeatureTypes[];
inline constexpr int kFeatureTypeCount = 44;

class FeatureGraph {
public:
    // Appends to the timeline. Assigns feature id (and output_body id where
    // applicable) if unset. Returns the feature id.
    EntityId add(Feature f);
    bool remove(const EntityId& id);  // fails if a later feature references it
    bool set_suppressed(const EntityId& id, bool suppressed);
    // Update params and regenerate later; returns false if feature missing.
    bool set_params(const EntityId& id, nlohmann::json params);
    // Reorder: feature ends at `new_index`. Fails (no mutation) if the move
    // would place it before a dependency or after a dependent, or on bad input.
    bool move(const EntityId& id, int new_index);
    // Sets Feature::name. Returns false if feature missing.
    bool rename(const EntityId& id, const std::string& name);

    Feature* feature(const EntityId& id);
    const Feature* feature(const EntityId& id) const;
    const std::vector<Feature>& timeline() const { return timeline_; }

    VariableTable& variables() { return variables_; }
    const VariableTable& variables() const { return variables_; }

    // True if any later feature references `id` in its params.
    bool has_dependents(const EntityId& id) const;

    // Rollback bar: features at timeline position >= index are skipped during
    // regenerate (like temporary suppression). -1 (default) = end of timeline.
    // Persisted with the graph. Returns false on out-of-range index.
    bool set_rollback(int index);
    int rollback() const { return rollback_index_; }

    // Feature that stopped the last regenerate (null if it succeeded) and its
    // error message. Lets the UI badge the offending timeline row.
    const EntityId& last_failed_feature() const { return last_failed_; }
    const std::string& last_error() const { return last_error_; }

    const OpResult& last_result() const { return last_result_; }
    void set_last_result(OpResult r) { last_result_ = std::move(r); }

    // Non-fatal notes from the last regenerate: (feature id, message). A fillet
    // that lost some of its edges on a rebuild still builds and says so here.
    const std::vector<std::pair<std::string, std::string>>& warnings() const {
        return warnings_;
    }
    void add_warning(const EntityId& feature, std::string message) {
        warnings_.emplace_back(feature.str(), std::move(message));
    }

    // Full rebuild: removes all graph-owned bodies from the document and
    // replays the timeline. On failure, err names the offending feature and
    // the document is left with features applied up to that point.
    bool regenerate(Document& doc, std::string* err = nullptr);

    // Apply one feature (timeline row or nested If/For child) against `env`.
    bool apply_feature(Document& doc, Feature& f, const std::map<std::string, double>& env,
                       std::string* err = nullptr);

    nlohmann::json to_json() const;
    static FeatureGraph from_json(const nlohmann::json& j);

    CueMemory& cues() { return cues_; }
    const CueMemory& cues() const { return cues_; }

private:
    bool apply(Document& doc, Feature& f, const std::map<std::string, double>& env,
               std::string* err);

    std::vector<Feature> timeline_;
    VariableTable variables_;
    int rollback_index_ = -1;
    EntityId last_failed_;
    std::string last_error_;
    OpResult last_result_;
    std::vector<std::pair<std::string, std::string>> warnings_;
    // Body ids created by the last regenerate. Needed so bodies belonging to
    // features that were since removed from the timeline still get cleaned up.
    std::vector<EntityId> generated_;
    CueMemory cues_;
};

}  // namespace sx
