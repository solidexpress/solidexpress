#include "sx/query.hpp"

#include <algorithm>
#include <sstream>

#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include "sx/occt_types.hpp"
#include <TopoDS.hxx>

#include "sx/cards.hpp"
#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/features.hpp"

namespace sx {
namespace {

std::string trim_key(const std::string& s) {
    auto a = s.find_first_not_of(" \t");
    auto b = s.find_last_not_of(" \t");
    if (a == std::string::npos) return {};
    return s.substr(a, b - a + 1);
}

}  // namespace

std::vector<QueryHit> run_query(const Document& doc, const std::string& query) {
    std::vector<QueryHit> hits;
    std::string type_filter;
    std::string created_by;
    std::string adjacent_to;
    std::istringstream in(query);
    std::string tok;
    while (in >> tok) {
        auto eq = tok.find('=');
        if (eq == std::string::npos) continue;
        std::string k = trim_key(tok.substr(0, eq));
        std::string v = trim_key(tok.substr(eq + 1));
        if (k == "type") type_filter = v;
        if (k == "created-by") created_by = v;
        if (k == "adjacent-to") adjacent_to = v;
    }
    if (!adjacent_to.empty()) {
        try {
            const EntityId seed = EntityId::from_string(adjacent_to);
            const Card* c = doc.cards().find(seed);
            if (c) {
                for (const auto& r : c->relations) {
                    const Card* rc = doc.cards().find(r);
                    const std::string kind = rc ? to_string(rc->kind) : "face";
                    if (!type_filter.empty() && kind != type_filter &&
                        !(type_filter == "face" && kind == "face"))
                        continue;
                    if (r == seed) continue;
                    hits.push_back({r, kind});
                }
            }
        } catch (...) {
        }
        return hits;
    }
    if (!created_by.empty()) {
        try {
            const Feature* f = doc.graph().feature(EntityId::from_string(created_by));
            if (f && !f->output_body.is_null()) {
                const Body* b = doc.body(f->output_body);
                if (b) {
                    EntityKind want = EntityKind::Face;
                    if (type_filter == "edge") want = EntityKind::Edge;
                    if (type_filter == "body") {
                        hits.push_back({b->id, "body"});
                        return hits;
                    }
                    auto it = b->subshape_ids.find(want);
                    if (it != b->subshape_ids.end()) {
                        for (const auto& id : it->second)
                            hits.push_back({id, type_filter.empty() ? "face" : type_filter});
                    }
                }
            }
        } catch (...) {
        }
        return hits;
    }
    if (type_filter == "body" || type_filter.empty()) {
        for (const auto& id : doc.body_ids()) hits.push_back({id, "body"});
    }
    return hits;
}

std::string card_digest(const Feature& f) {
    std::ostringstream ss;
    ss << to_string(f.type);
    if (!f.name.empty()) ss << " “" << f.name << "”";
    if (f.params.contains("kind")) ss << " " << f.params["kind"].get<std::string>();
    if (f.params.contains("op")) ss << " " << f.params["op"].get<std::string>();
    if (f.params.contains("end")) ss << " end=" << f.params["end"].get<std::string>();
    if (f.params.contains("diameter")) {
        const auto& d = f.params["diameter"];
        if (d.is_number()) {
            ss << " Ø" << d.get<double>();
        } else if (d.is_string()) {
            const std::string& s = d.get_ref<const std::string&>();
            // Try to parse numeric strings; otherwise, print the raw string (e.g. "=D")
            try {
                size_t pos = 0;
                double val = std::stod(s, &pos);
                while (pos < s.size() &&
                       std::isspace(static_cast<unsigned char>(s[pos]))) {
                    ++pos;
                }
                if (pos == s.size()) {
                    ss << " Ø" << val;
                } else {
                    ss << " Ø" << s;
                }
            } catch (...) {
                ss << " Ø" << s;
            }
        }
    }
    if (f.params.contains("context")) ss << " in-context";
    if (f.params.contains("recipe")) ss << " recipe=" << f.params["recipe"].get<std::string>();
    if (f.type == FeatureType::IfBlock) {
        ss << " if ";
        if (f.params.contains("condition")) ss << f.params["condition"].dump();
        if (f.params.contains("last_branch")) ss << " -> " << f.params["last_branch"].get<std::string>();
    }
    if (f.type == FeatureType::ForBlock) {
        ss << " for " << f.params.value("var", "i");
        if (f.params.contains("last_iterations") && f.params["last_iterations"].is_number())
            ss << " x" << static_cast<int>(f.params["last_iterations"].get<double>());
    }
    return ss.str();
}

namespace {

// MapShapes stores one orientation. A face wire often carries the other.
// Membership is the edge, not which way the wire walks it.
int edge_index(const sx::occt::ShapeIndexedMap& edges, TopoDS_Shape edge) {
    const int direct = edges.FindIndex(edge);
    if (direct >= 1) return direct;
    edge.Reverse();
    return edges.FindIndex(edge);
}

}  // namespace

std::vector<EntityId> edges_of_face(const Document& doc, const EntityId& face) {
    std::vector<EntityId> out;
    auto ref = doc.find_subshape(face);
    if (!ref || ref->kind != EntityKind::Face) return out;
    const Body* body = doc.body(ref->body);
    if (!body) return out;
    TopoDS_Shape face_shape = doc.resolve(face);
    if (face_shape.IsNull() || face_shape.ShapeType() != TopAbs_FACE) return out;
    auto it = body->subshape_ids.find(EntityKind::Edge);
    if (it == body->subshape_ids.end()) return out;
    sx::occt::ShapeIndexedMap edges;
    TopExp::MapShapes(body->shape, TopAbs_EDGE, edges);
    std::vector<int> seen;
    for (TopExp_Explorer ex(face_shape, TopAbs_EDGE); ex.More(); ex.Next()) {
        const int idx = edge_index(edges, ex.Current());
        if (idx < 1 || idx > static_cast<int>(it->second.size())) continue;
        if (std::find(seen.begin(), seen.end(), idx) != seen.end()) continue;
        seen.push_back(idx);
        out.push_back(it->second[static_cast<size_t>(idx - 1)]);
    }
    return out;
}

}  // namespace sx
