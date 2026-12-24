#pragma once
// Shared selector grammar for menus, walks, and MCP.
// Examples: "top faces", "vertical edges", "holes Ø10", "fillets R2",
// "tangent from <ref>". Bad syntax returns a named diagnostic, never a
// silent empty hit list.

#include <string>
#include <vector>

#include "sx/result.hpp"
#include "sx/topo_ref.hpp"

namespace sx {

class Document;

struct SelectorResult {
    OpResult status;
    std::vector<TopoRef> refs;
    std::string summary;
};

SelectorResult eval_selector(const Document& doc, const std::string& query);

}  // namespace sx
