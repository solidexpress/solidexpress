#pragma once
// OpenSCAD (.scad / .csg) importer: customizer variables → Parameter Sheet,
// modules/functions inlined, if/for preserved as native IfBlock/ForBlock,
// minkowski() lowered by the 6-step 99.9% ladder.

#include <nlohmann/json.hpp>

#include <string>
#include <vector>

#include "sx/ids.hpp"

namespace sx {

class Document;

struct OpenScadWarning {
    std::string code;
    std::string message;
    int line = 0;
    std::string node;
};

struct MinkowskiStats {
    int seen = 0;
    int lowered = 0;
    int diagnostic = 0;
    std::vector<std::string> tiers;  // one entry per minkowski node: tier name
};

struct OpenScadImportResult {
    bool ok = false;
    std::string code;
    std::string message;
    std::vector<EntityId> ids;
    std::vector<OpenScadWarning> warnings;
    MinkowskiStats minkowski;
    nlohmann::json extra = nlohmann::json::object();
};

// Import from source text, or from `path` when `source` is empty.
OpenScadImportResult import_openscad(Document& doc, const std::string& source,
                                     const std::string& path = {});

nlohmann::json openscad_import_to_json(const OpenScadImportResult& r);

}  // namespace sx
