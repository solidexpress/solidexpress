#pragma once
// Stable topological references over ADR-002 EntityId UUIDs.
// Compact string ids resolve through Document::find_subshape after naming
// remaps survivors. Ordering uses quantized geometry keys, never pointers
// or raw TopExp explorer order.

#include <optional>
#include <string>
#include <vector>

#include "sx/entity.hpp"
#include "sx/ids.hpp"

namespace sx {

class Document;

struct TopoRef {
    EntityId id;
    EntityKind kind = EntityKind::Face;
    EntityId body;

    std::string str() const;  // "F:<uuid>" / "E:<uuid>" / "V:<uuid>"
    bool operator==(const TopoRef& o) const { return id == o.id; }
    bool operator<(const TopoRef& o) const { return id < o.id; }
};

std::optional<TopoRef> parse_topo_ref(const Document& doc, const std::string& text);
std::optional<TopoRef> topo_ref_of(const Document& doc, const EntityId& id);

// All face/edge/vertex refs on `doc`, sorted by quantized key then UUID.
std::vector<TopoRef> list_topo_refs(const Document& doc);

}  // namespace sx
