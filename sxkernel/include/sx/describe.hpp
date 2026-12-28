#pragma once
// Structured model / topology / verify JSON for sx_query and the MCP server.
// Deterministic: bodies, faces, and edges are sorted by compact TopoRef then id.

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;
class Sketch;
struct SolveResult;

nlohmann::json describe_document(const Document& doc, bool compact = false);
nlohmann::json describe_face(const Document& doc, const EntityId& id);
nlohmann::json describe_edge(const Document& doc, const EntityId& id);
nlohmann::json describe_sketch(const Sketch& sketch, const SolveResult* solve = nullptr);

// Dry-run helpers. Empty edge list uses every edge of `body`.
nlohmann::json fillet_dry_run(const Document& doc, const EntityId& body,
                              const std::vector<EntityId>& edges);
nlohmann::json shell_dry_run(const Document& doc, const EntityId& body);

// spec keys (all optional): bbox [xmin,ymin,zmin,xmax,ymax,zmax], volume,
// surface_area, mass, com [x,y,z], bodies, faces, edges, watertight,
// points_inside [[x,y,z],...], points_outside, print {min_wall, bed:[x,y,z]},
// tol (absolute, default 1e-3), volume_rel (relative volume, default 1e-6).
nlohmann::json verify_spec(const Document& doc, const nlohmann::json& spec);

}  // namespace sx
