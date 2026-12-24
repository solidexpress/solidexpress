#include "sx/topo_ref.hpp"

#include "sx/document.hpp"
#include "sx/naming.hpp"

#include <algorithm>

namespace sx {
namespace {

char kind_prefix(EntityKind k) {
    switch (k) {
        case EntityKind::Face: return 'F';
        case EntityKind::Edge: return 'E';
        case EntityKind::Vertex: return 'V';
        default: return '?';
    }
}

EntityKind kind_from_prefix(char c) {
    switch (c) {
        case 'F':
        case 'f':
            return EntityKind::Face;
        case 'E':
        case 'e':
            return EntityKind::Edge;
        case 'V':
        case 'v':
            return EntityKind::Vertex;
        default:
            return EntityKind::Body;
    }
}

}  // namespace

std::string TopoRef::str() const {
    std::string out;
    out.push_back(kind_prefix(kind));
    out.push_back(':');
    out += id.str();
    return out;
}

std::optional<TopoRef> topo_ref_of(const Document& doc, const EntityId& id) {
    auto loc = doc.find_subshape(id);
    if (!loc) return std::nullopt;
    return TopoRef{id, loc->kind, loc->body};
}

std::optional<TopoRef> parse_topo_ref(const Document& doc, const std::string& text) {
    if (text.empty()) return std::nullopt;
    std::string uuid = text;
    EntityKind want = EntityKind::Body;
    if (text.size() > 2 && (text[1] == ':' || text[1] == '/')) {
        want = kind_from_prefix(text[0]);
        uuid = text.substr(2);
    }
    EntityId id;
    try {
        id = EntityId::from_string(uuid);
    } catch (...) {
        return std::nullopt;
    }
    auto ref = topo_ref_of(doc, id);
    if (!ref) return std::nullopt;
    if (want != EntityKind::Body && ref->kind != want) return std::nullopt;
    return ref;
}

std::vector<TopoRef> list_topo_refs(const Document& doc) {
    struct Row {
        std::string key;
        TopoRef ref;
    };
    std::vector<Row> rows;
    for (const auto& bid : doc.body_ids()) {
        const Body* b = doc.body(bid);
        if (!b) continue;
        for (EntityKind kind : {EntityKind::Face, EntityKind::Edge, EntityKind::Vertex}) {
            auto it = b->subshape_ids.find(kind);
            if (it == b->subshape_ids.end()) continue;
            auto sigs = naming::signatures(b->shape, kind);
            const size_t n = std::min(sigs.size(), it->second.size());
            for (size_t i = 0; i < n; ++i) {
                TopoRef r{it->second[i], kind, bid};
                rows.push_back({naming::quantized_key(sigs[i], kind) + "|" + r.id.str(), r});
            }
        }
    }
    std::stable_sort(rows.begin(), rows.end(),
                     [](const Row& a, const Row& b) { return a.key < b.key; });
    std::vector<TopoRef> out;
    out.reserve(rows.size());
    for (auto& row : rows) out.push_back(std::move(row.ref));
    return out;
}

}  // namespace sx
