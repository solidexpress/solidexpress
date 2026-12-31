#include "sx/describe.hpp"

#include <algorithm>
#include <cmath>
#include <limits>
#include <map>
#include <sstream>
#include <string>
#include <vector>

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepClass3d_SolidClassifier.hxx>
#include <BRepGProp.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/features.hpp"
#include "sx/in_context.hpp"
#include "sx/manifold.hpp"
#include "sx/xref.hpp"
#include "sx/joints.hpp"
#include "sx/mates.hpp"
#include "sx/materials.hpp"
#include "sx/measure.hpp"
#include "sx/occt_types.hpp"
#include "sx/print.hpp"
#include "sx/print_split.hpp"
#include "sx/query.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/solver.hpp"
#include "sx/topo_ref.hpp"

namespace sx {
namespace {

nlohmann::json vec3(double x, double y, double z) { return nlohmann::json::array({x, y, z}); }

nlohmann::json vec3a(const std::array<double, 3>& a) { return vec3(a[0], a[1], a[2]); }

std::string surface_name(GeomAbs_SurfaceType t) {
    switch (t) {
        case GeomAbs_Plane:
            return "plane";
        case GeomAbs_Cylinder:
            return "cylinder";
        case GeomAbs_Cone:
            return "cone";
        case GeomAbs_Sphere:
            return "sphere";
        case GeomAbs_Torus:
            return "torus";
        default:
            return "spline";
    }
}

std::string curve_name(GeomAbs_CurveType t) {
    switch (t) {
        case GeomAbs_Line:
            return "line";
        case GeomAbs_Circle:
            return "circle";
        case GeomAbs_Ellipse:
            return "arc";
        default:
            return "spline";
    }
}

std::string entity_type_name(SketchEntityType t) {
    switch (t) {
        case SketchEntityType::Point:
            return "point";
        case SketchEntityType::Line:
            return "line";
        case SketchEntityType::Circle:
            return "circle";
        case SketchEntityType::Arc:
            return "arc";
        case SketchEntityType::Spline:
            return "spline";
        case SketchEntityType::Ellipse:
            return "ellipse";
        case SketchEntityType::EllipticalArc:
            return "elliptical_arc";
    }
    return "point";
}

int geom_dof(SketchEntityType t, size_t nparams) {
    switch (t) {
        case SketchEntityType::Point:
            return 2;
        case SketchEntityType::Line:
            return 4;
        case SketchEntityType::Circle:
            return 3;
        case SketchEntityType::Arc:
            return 5;
        case SketchEntityType::Ellipse:
            return 5;
        case SketchEntityType::EllipticalArc:
            return 7;
        case SketchEntityType::Spline:
            return static_cast<int>(std::max<size_t>(2, nparams));
    }
    return 2;
}

std::string compact_ref(const Document& doc, const EntityId& id) {
    auto r = topo_ref_of(doc, id);
    return r ? r->str() : id.str();
}

gp_Pnt face_sample(const TopoDS_Face& face) {
    BRepAdaptor_Surface surf(face);
    const double u = 0.5 * (surf.FirstUParameter() + surf.LastUParameter());
    const double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
    return surf.Value(u, v);
}

gp_Dir face_normal(const TopoDS_Face& face) {
    BRepAdaptor_Surface surf(face);
    const double u = 0.5 * (surf.FirstUParameter() + surf.LastUParameter());
    const double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
    gp_Pnt p;
    gp_Vec du, dv;
    surf.D1(u, v, p, du, dv);
    gp_Vec n = du.Crossed(dv);
    if (n.SquareMagnitude() < 1e-18) return gp_Dir(0, 0, 1);
    if (face.Orientation() == TopAbs_REVERSED) n.Reverse();
    return gp_Dir(n);
}

std::string inner_outer_of(const TopoDS_Face& face, GeomAbs_SurfaceType t) {
    if (t != GeomAbs_Cylinder && t != GeomAbs_Cone) return "";
    BRepAdaptor_Surface surf(face);
    gp_Ax1 axis = t == GeomAbs_Cylinder ? surf.Cylinder().Axis() : surf.Cone().Axis();
    gp_Pnt p = face_sample(face);
    gp_Vec radial(axis.Location(), p);
    gp_Vec ax(axis.Direction().XYZ());
    gp_Vec along = ax.Multiplied(radial.Dot(ax));
    gp_Vec out = radial.Subtracted(along);
    if (out.SquareMagnitude() < 1e-18) return "inner";
    gp_Dir n = face_normal(face);
    return n.Dot(gp_Dir(out)) < 0.0 ? "inner" : "outer";
}

std::string semantic_of(const std::string& surface, const std::string& inner_outer,
                        const gp_Dir& n, const measure::BBox& box, const gp_Pnt& sample,
                        const std::string& created_type) {
    if (created_type == "fillet" || surface == "torus") return "fillet";
    if (inner_outer == "inner") return "hole_wall";
    if (surface == "plane") {
        if (std::abs(n.Z()) > 0.9) {
            const double midz = 0.5 * (box.min[2] + box.max[2]);
            return sample.Z() >= midz ? "top" : "bottom";
        }
        return "side";
    }
    return "side";
}

std::string convexity_of(const TopoDS_Edge& edge, const TopoDS_Face& fa, const TopoDS_Face& fb) {
    gp_Dir na = face_normal(fa);
    gp_Dir nb = face_normal(fb);
    gp_Vec cross = gp_Vec(na).Crossed(gp_Vec(nb));
    if (cross.SquareMagnitude() < 1e-8) return "smooth";
    BRepAdaptor_Curve c(edge);
    const double t = 0.5 * (c.FirstParameter() + c.LastParameter());
    gp_Pnt p;
    gp_Vec tan;
    c.D1(t, p, tan);
    if (tan.SquareMagnitude() < 1e-18) return "smooth";
    return tan.Dot(cross) > 0.0 ? "convex" : "concave";
}

std::map<EntityId, EntityId> body_created_by(const Document& doc) {
    std::map<EntityId, EntityId> out;
    for (const auto& f : doc.graph().timeline()) {
        if (!f.output_body.is_null()) out[f.output_body] = f.id;
        for (const auto& extra : f.output_bodies)
            if (!extra.is_null()) out[extra] = f.id;
        if (f.params.contains("target") && f.params["target"].is_string()) {
            try {
                const Feature* tgt = doc.graph().feature(EntityId::from_string(
                    f.params["target"].get<std::string>()));
                if (tgt && !tgt->output_body.is_null()) out[tgt->output_body] = f.id;
            } catch (...) {
            }
        }
    }
    return out;
}

nlohmann::json feature_json(const Feature& f) {
    nlohmann::json j;
    j["id"] = f.id.str();
    j["name"] = f.name;
    j["type"] = to_string(f.type);
    j["params"] = f.params;
    j["suppressed"] = f.suppressed;
    j["role"] = (f.type == FeatureType::Sketch || f.type == FeatureType::Path ||
                 f.type == FeatureType::Sketch3D)
                    ? "sketch"
                    : "feature";
    j["error"] = "";
    j["warning"] = "";
    j["output_body"] = f.output_body.is_null() ? "" : f.output_body.str();
    nlohmann::json extras = nlohmann::json::array();
    for (const auto& id : f.output_bodies) extras.push_back(id.str());
    j["output_bodies"] = extras;
    if (f.params.contains("cutter_id")) j["cutter_id"] = f.params["cutter_id"];
    if (f.params.contains("piece_ids")) j["piece_ids"] = f.params["piece_ids"];
    if (f.params.contains("source")) j["source"] = f.params["source"];
    if (f.params.contains("mode")) j["mode"] = f.params["mode"];
    if (f.params.contains("fit")) j["fit"] = f.params["fit"];
    if (f.type == FeatureType::IfBlock) {
        j["condition"] = f.params.value("condition", nlohmann::json(""));
        j["evaluated_branch"] = f.params.value("last_branch", "");
        j["condition_value"] = f.params.value("last_condition", 0.0);
    }
    if (f.type == FeatureType::ForBlock) {
        j["var"] = f.params.value("var", f.params.value("variable", "i"));
        j["combine"] = f.params.value("combine", "union");
        j["iteration_count"] = f.params.value("last_iterations", 0);
    }
    return j;
}

bool point_in_body(const TopoDS_Shape& shape, const gp_Pnt& p) {
    BRepClass3d_SolidClassifier cl(shape);
    cl.Perform(p, 1e-7);
    return cl.State() == TopAbs_IN;
}

}  // namespace

nlohmann::json describe_face(const Document& doc, const EntityId& id) {
    nlohmann::json j;
    j["id"] = id.str();
    j["ref"] = compact_ref(doc, id);
    const TopoDS_Shape sh = doc.resolve(id);
    if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) {
        j["ok"] = false;
        return j;
    }
    const TopoDS_Face face = TopoDS::Face(sh);
    BRepAdaptor_Surface surf(face);
    const auto st = surf.GetType();
    j["surface"] = surface_name(st);
    j["radius"] = nullptr;
    j["axis"] = nullptr;
    if (st == GeomAbs_Cylinder) {
        j["radius"] = surf.Cylinder().Radius();
        auto loc = surf.Cylinder().Location();
        auto dir = surf.Cylinder().Axis().Direction();
        j["axis"] = nlohmann::json{{"origin", vec3(loc.X(), loc.Y(), loc.Z())},
                                   {"dir", vec3(dir.X(), dir.Y(), dir.Z())}};
    } else if (st == GeomAbs_Sphere) {
        j["radius"] = surf.Sphere().Radius();
    } else if (st == GeomAbs_Torus) {
        j["radius"] = surf.Torus().MinorRadius();
    } else if (st == GeomAbs_Cone) {
        j["radius"] = surf.Cone().RefRadius();
        auto loc = surf.Cone().Location();
        auto dir = surf.Cone().Axis().Direction();
        j["axis"] = nlohmann::json{{"origin", vec3(loc.X(), loc.Y(), loc.Z())},
                                   {"dir", vec3(dir.X(), dir.Y(), dir.Z())}};
    }
    j["inner_outer"] = inner_outer_of(face, st);
    {
        const gp_Dir n = face_normal(face);
        j["normal"] = vec3(n.X(), n.Y(), n.Z());
        GProp_GProps gp;
        BRepGProp::SurfaceProperties(face, gp);
        const gp_Pnt c = gp.CentreOfMass();
        j["centroid"] = vec3(c.X(), c.Y(), c.Z());
        auto fbox = measure::bounding_box(doc, id);
        if (fbox) {
            j["bbox"] = {{"min", vec3a(fbox->min)}, {"max", vec3a(fbox->max)}};
        }
    }
    nlohmann::json edges = nlohmann::json::array();
    for (const auto& e : edges_of_face(doc, id)) edges.push_back(compact_ref(doc, e));
    j["edges"] = edges;
    j["area"] = measure::face_area(doc, id);
    auto own = doc.owning_body(id);
    std::string created;
    std::string created_type;
    if (own) {
        auto map = body_created_by(doc);
        auto it = map.find(*own);
        if (it != map.end()) {
            created = it->second.str();
            const Feature* f = doc.graph().feature(it->second);
            if (f) created_type = to_string(f->type);
        }
    }
    j["created_by"] = created;
    measure::BBox box{};
    if (own) {
        auto b = measure::bounding_box(doc, *own);
        if (b) box = *b;
    }
    gp_Pnt sample = face_sample(face);
    j["semantic_tag"] =
        semantic_of(j["surface"], j["inner_outer"], face_normal(face), box, sample, created_type);
    j["visible"] = true;
    j["ok"] = true;
    return j;
}

nlohmann::json describe_edge(const Document& doc, const EntityId& id) {
    nlohmann::json j;
    j["id"] = id.str();
    j["ref"] = compact_ref(doc, id);
    const TopoDS_Shape sh = doc.resolve(id);
    if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) {
        j["ok"] = false;
        return j;
    }
    const TopoDS_Edge edge = TopoDS::Edge(sh);
    BRepAdaptor_Curve c(edge);
    auto ct = c.GetType();
    std::string curve = curve_name(ct);
    if (ct == GeomAbs_Circle) {
        const double first = c.FirstParameter();
        const double last = c.LastParameter();
        curve = std::abs((last - first) - 2.0 * M_PI) < 1e-6 ? "circle" : "arc";
        j["radius"] = c.Circle().Radius();
    } else {
        j["radius"] = nullptr;
    }
    j["curve"] = curve;
    j["length"] = measure::edge_length(doc, id);
    nlohmann::json adj = nlohmann::json::array();
    auto own = doc.owning_body(id);
    std::string conv = "smooth";
    if (own) {
        const Body* b = doc.body(*own);
        if (b) {
            sx::occt::ShapeIndexedDataMapOfList map;
            TopExp::MapShapesAndAncestors(b->shape, TopAbs_EDGE, TopAbs_FACE, map);
            if (map.Contains(edge)) {
                const auto& faces = map.FindFromKey(edge);
                std::vector<TopoDS_Face> fs;
                for (auto it = faces.cbegin(); it != faces.cend(); ++it) {
                    if (it->ShapeType() == TopAbs_FACE) fs.push_back(TopoDS::Face(*it));
                }
                for (const auto& fsh : fs) {
                    // Match face id via body's face list.
                    auto fit = b->subshape_ids.find(EntityKind::Face);
                    if (fit != b->subshape_ids.end()) {
                        for (const auto& fid : fit->second) {
                            if (doc.resolve(fid).IsSame(fsh)) {
                                adj.push_back(compact_ref(doc, fid));
                                break;
                            }
                        }
                    }
                }
                if (fs.size() >= 2) conv = convexity_of(edge, fs[0], fs[1]);
            }
        }
    }
    j["adjacent_faces"] = adj;
    j["convexity"] = conv;
    j["visible"] = true;
    j["ok"] = true;
    return j;
}

nlohmann::json describe_document(const Document& doc, bool compact) {
    nlohmann::json out;
    out["revision"] = doc.revision();
    out["kind"] = doc.kind() == Document::Kind::Assembly ? "assembly" : "part";
    auto created = body_created_by(doc);
    nlohmann::json bodies = nlohmann::json::array();
    auto bids = doc.body_ids();
    std::sort(bids.begin(), bids.end());
    for (const auto& bid : bids) {
        const Body* b = doc.body(bid);
        if (!b) continue;
        nlohmann::json bj;
        bj["id"] = bid.str();
        bj["name"] = b->name;
        bj["material"] = b->material;
        bj["hidden"] = false;
        auto mp = measure::mass_properties(doc, bid);
        auto box = measure::bounding_box(doc, bid);
        if (mp) {
            bj["volume"] = mp->volume;
            bj["surface_area"] = mp->surface_area;
            bj["centre_of_mass"] = vec3a(mp->center_of_mass);
            double dens = 1.0;
            if (auto mat = materials::find(b->material)) dens = mat->density_g_cm3;
            bj["mass"] = dens * mp->volume / 1000.0;
        } else {
            bj["volume"] = 0.0;
            bj["surface_area"] = 0.0;
            bj["centre_of_mass"] = vec3(0, 0, 0);
            bj["mass"] = 0.0;
        }
        if (box) {
            bj["bbox"] = {{"min", vec3a(box->min)}, {"max", vec3a(box->max)}};
        }
        auto cit = created.find(bid);
        bj["created_by"] = cit == created.end() ? "" : cit->second.str();
        nlohmann::json faces = nlohmann::json::array();
        nlohmann::json edges = nlohmann::json::array();
        auto refs = list_topo_refs(doc);
        if (!compact) {
            for (const auto& r : refs) {
                if (r.body != bid) continue;
                if (r.kind == EntityKind::Face) faces.push_back(describe_face(doc, r.id));
                if (r.kind == EntityKind::Edge) edges.push_back(describe_edge(doc, r.id));
            }
        }
        bj["faces"] = faces;
        bj["edges"] = edges;
        auto counts = shape::count(b->shape);
        bj["face_count"] = counts.faces;
        bj["edge_count"] = counts.edges;
        bj["watertight"] = shape::is_valid(b->shape) && counts.solids >= 1 && mp && mp->volume > 0.0;
        bodies.push_back(bj);
    }
    out["bodies"] = bodies;
    nlohmann::json feats = nlohmann::json::array();
    for (const auto& f : doc.graph().timeline()) {
        auto fj = feature_json(f);
        if (f.type == FeatureType::Sketch && f.sketch) {
            fj["sketch"] = describe_sketch(*f.sketch);
            const auto& p = f.params;
            fj["host_face"] = "";
            if (p.contains("host_face") && p["host_face"].is_string()) {
                fj["host_face"] = p["host_face"].get<std::string>();
            }
            fj["host_plane"] = nlohmann::json();
            if (p.contains("plane_origin") && !p["plane_origin"].is_null()) {
                fj["host_plane"] = p["plane_origin"];
            }
            fj["offset"] = 0.0;
            if (p.contains("offset") && p["offset"].is_number()) {
                fj["offset"] = p["offset"].get<double>();
            }
        }
        for (const auto& w : doc.graph().warnings()) {
            if (w.first == f.id.str()) fj["warning"] = w.second;
        }
        feats.push_back(fj);
    }
    out["features"] = feats;
    nlohmann::json inst = nlohmann::json::array();
    for (const auto& i : doc.instances()) {
        inst.push_back({{"id", i.id.str()},
                        {"name", i.name},
                        {"source_body", i.source_body.str()},
                        {"translation", vec3a(i.translation)},
                        {"material", i.material},
                        {"fixed", i.fixed}});
    }
    out["instances"] = inst;
    nlohmann::json mates = nlohmann::json::array();
    for (const auto& m : doc.mates()) {
        mates.push_back({{"id", m.id.str()},
                         {"name", m.name},
                         {"type", to_string(m.type)},
                         {"a", m.face_a.str()},
                         {"b", m.face_b.str()},
                         {"instance_a", m.instance_a.is_null() ? "" : m.instance_a.str()},
                         {"instance_b", m.instance_b.is_null() ? "" : m.instance_b.str()},
                         {"offset", m.offset},
                         {"fit", m.fit},
                         {"flip", m.flip}});
    }
    out["mates"] = mates;
    nlohmann::json joints = nlohmann::json::array();
    for (const auto& j : doc.joints()) {
        joints.push_back({{"id", j.id.str()},
                          {"name", j.name},
                          {"type", to_string(j.type)},
                          {"value", j.value},
                          {"limit_min", j.limit_min},
                          {"limit_max", j.limit_max},
                          {"has_limits", j.has_limits},
                          {"instance_b", j.b.instance.is_null() ? "" : j.b.instance.str()}});
    }
    out["joints"] = joints;
    nlohmann::json couplers = nlohmann::json::array();
    for (const auto& c : doc.couplers()) {
        couplers.push_back({{"id", c.id.str()},
                            {"name", c.name},
                            {"driver", c.driver.str()},
                            {"driven", c.driven.str()},
                            {"ratio", c.ratio},
                            {"mode", to_string(c.mode)}});
    }
    out["couplers"] = couplers;
    out["mate_count"] = static_cast<int>(doc.mates().size());
    out["joint_count"] = static_cast<int>(doc.joints().size());
    out["instance_count"] = static_cast<int>(doc.instances().size());
    out["print_setup"] = doc.print_setup();
    out["fit_profile"] = fit_profile_public_json(doc.active_fit_profile());
    nlohmann::json clr = nlohmann::json::array();
    for (const auto& c : print_check_clearance(doc)) {
        clr.push_back({{"a", c.a.str()},
                       {"b", c.b.str()},
                       {"class", c.cls},
                       {"distance_mm", c.distance_mm},
                       {"point_a", c.point_a},
                       {"point_b", c.point_b},
                       {"face_a", c.face_a.is_null() ? "" : c.face_a.str()},
                       {"face_b", c.face_b.is_null() ? "" : c.face_b.str()}});
    }
    out["print_clearance"] = clr;
    nlohmann::json bed_e = nlohmann::json::array();
    for (const auto& id : print_bed_edges(doc)) bed_e.push_back(id.str());
    out["print_bed_edges"] = bed_e;
    out["printable_checklist"] = printable_checklist_json(make_printable_checklist(doc));
    out["materials"] = materials::list_json();
    {
        nlohmann::json man = nlohmann::json::object();
        for (const auto& f : doc.graph().timeline()) {
            if (!f.params.is_object() || !f.params.contains("recipe") ||
                !f.params["recipe"].is_string() || f.params["recipe"].get<std::string>() != "manifold")
                continue;
            man["feature"] = f.id.str();
            man["body"] = f.output_body.is_null() ? "" : f.output_body.str();
            if (f.params.contains("ports")) man["ports"] = f.params["ports"];
            if (f.params.contains("gallery_radius_mm") && f.params["gallery_radius_mm"].is_number())
                man["gallery_radius_mm"] = f.params["gallery_radius_mm"].get<double>();
            break;
        }
        if (!man.empty()) out["manifold"] = man;
    }
    nlohmann::json xrefs = nlohmann::json::array();
    for (const auto& c : doc.contexts()) {
        xrefs.push_back({{"id", c.id.str()},
                         {"name", c.name},
                         {"source_body", c.source_body.str()},
                         {"consumer_feature", c.consumer_feature.str()},
                         {"stale", is_context_stale(doc, c.id)},
                         {"mode", "snapshot"}});
    }
    out["contexts"] = xrefs;
    nlohmann::json links = nlohmann::json::array();
    for (const auto& L : doc.in_context_links()) {
        auto st = in_context_status(doc, L.id);
        links.push_back(in_context_status_json(st));
    }
    out["in_context"] = links;
    return out;
}

nlohmann::json describe_sketch(const Sketch& sketch, const SolveResult* solve) {
    nlohmann::json j;
    j["id"] = sketch.id().str();
    j["name"] = sketch.name();
    const auto& pl = sketch.plane();
    j["plane"] = {{"origin", vec3a(pl.origin)}, {"x", vec3a(pl.x_dir)}, {"y", vec3a(pl.y_dir)}};
    nlohmann::json ents = nlohmann::json::array();
    std::map<std::string, int> hits;
    for (const auto& c : sketch.constraints()) {
        if (!c.driving) continue;
        for (const auto& r : c.refs) hits[r.entity.str()] += 1;
    }
    int total_dof = solve ? solve->dofs : -1;
    for (const auto& e : sketch.entities()) {
        nlohmann::json ej;
        ej["id"] = e.id.str();
        ej["type"] = entity_type_name(e.type);
        ej["construction"] = e.construction;
        int gd = geom_dof(e.type, e.params.size());
        int locked = hits[e.id.str()];
        int edof = total_dof == 0 ? 0 : std::max(0, gd - locked);
        ej["dof"] = edof;
        ents.push_back(ej);
    }
    j["entities"] = ents;
    nlohmann::json cons = nlohmann::json::array();
    for (const auto& c : sketch.constraints()) {
        nlohmann::json cj;
        cj["id"] = c.id.str();
        cj["type"] = to_string(c.type);
        cj["value"] = c.value;
        cj["driving"] = c.driving;
        cj["weak"] = c.weak;
        nlohmann::json refs = nlohmann::json::array();
        for (const auto& r : c.refs) refs.push_back({{"entity", r.entity.str()}});
        cj["refs"] = refs;
        cons.push_back(cj);
    }
    j["constraints"] = cons;
    j["entity_count"] = static_cast<int>(sketch.entities().size());
    j["constraint_count"] = static_cast<int>(sketch.constraints().size());
    j["dof"] = total_dof;
    nlohmann::json conflicting = nlohmann::json::array();
    nlohmann::json redundant = nlohmann::json::array();
    if (solve) {
        for (const auto& id : solve->conflicting) conflicting.push_back(id.str());
        for (const auto& id : solve->redundant) redundant.push_back(id.str());
    }
    j["conflicting"] = conflicting;
    j["redundant"] = redundant;
    nlohmann::json issues = nlohmann::json::array();
    for (const auto& iss : sketch.analyze()) {
        nlohmann::json ij{{"code", iss.code}, {"message", iss.message}};
        nlohmann::json ids = nlohmann::json::array();
        for (const auto& id : iss.entities) ids.push_back(id.str());
        ij["entities"] = ids;
        issues.push_back(ij);
    }
    j["issues"] = issues;
    std::string err;
    auto outlines = sketch.contour_outlines(0.05, &err);
    nlohmann::json regions = nlohmann::json::array();
    int idx = 0;
    for (const auto& r : outlines) {
        nlohmann::json rj;
        std::ostringstream id;
        id << "R:" << idx << ":" << static_cast<int>(std::lround(r.center[0] * 100.0)) << ":"
           << static_cast<int>(std::lround(r.center[1] * 100.0));
        rj["id"] = id.str();
        rj["centroid"] = nlohmann::json::array({r.center[0], r.center[1]});
        rj["area"] = r.area;
        nlohmann::json outer = nlohmann::json::array();
        for (const auto& p : r.outer) outer.push_back(nlohmann::json::array({p[0], p[1]}));
        rj["outer"] = outer;
        nlohmann::json holes = nlohmann::json::array();
        for (const auto& hole : r.holes) {
            nlohmann::json hp = nlohmann::json::array();
            for (const auto& p : hole) hp.push_back(nlohmann::json::array({p[0], p[1]}));
            holes.push_back(hp);
        }
        rj["holes"] = holes;
        regions.push_back(rj);
        ++idx;
    }
    j["regions"] = regions;
    return j;
}

nlohmann::json fillet_dry_run(const Document& doc, const EntityId& body,
                              const std::vector<EntityId>& edges) {
    nlohmann::json j;
    j["ok"] = true;
    const Body* b = doc.body(body);
    if (!b) {
        j["ok"] = false;
        j["message"] = "no body";
        return j;
    }
    std::vector<EntityId> use = edges;
    if (use.empty()) {
        auto it = b->subshape_ids.find(EntityKind::Edge);
        if (it != b->subshape_ids.end()) use = it->second;
    }
    double best = std::numeric_limits<double>::infinity();
    EntityId limit_edge;
    for (const auto& eid : use) {
        const double len = measure::edge_length(doc, eid);
        const double lim = 0.5 * len;
        if (lim < best) {
            best = lim;
            limit_edge = eid;
        }
    }
    if (!std::isfinite(best)) best = 0.0;
    j["max_radius"] = best;
    j["limiting_edge"] = limit_edge.is_null() ? "" : compact_ref(doc, limit_edge);
    return j;
}

nlohmann::json shell_dry_run(const Document& doc, const EntityId& body) {
    nlohmann::json j;
    auto box = measure::bounding_box(doc, body);
    if (!box) {
        j["ok"] = false;
        j["message"] = "no body";
        return j;
    }
    const double dx = box->max[0] - box->min[0];
    const double dy = box->max[1] - box->min[1];
    const double dz = box->max[2] - box->min[2];
    const double m = std::min({dx, dy, dz});
    j["ok"] = true;
    j["max_thickness"] = 0.5 * m;
    return j;
}

static bool near(double a, double b, double abs_tol, double rel_tol) {
    const double d = std::abs(a - b);
    const double scale = std::max({1.0, std::abs(a), std::abs(b)});
    return d <= abs_tol || d <= rel_tol * scale;
}

nlohmann::json verify_spec(const Document& doc, const nlohmann::json& spec) {
    nlohmann::json out;
    out["ok"] = true;
    nlohmann::json diffs = nlohmann::json::array();
    const double abs_tol = spec.value("tol", 1e-3);
    const double rel_tol = spec.value("volume_rel", 1e-6);
    auto add = [&](const std::string& name, const std::string& msg, bool pass) {
        diffs.push_back({{"name", name}, {"message", msg}, {"ok", pass}});
        if (!pass) out["ok"] = false;
    };
    auto desc = describe_document(doc);
    const auto& bodies = desc["bodies"];
    if (spec.contains("bodies")) {
        const int want = spec["bodies"].get<int>();
        const int got = static_cast<int>(bodies.size());
        add("bodies", "body count got " + std::to_string(got) + " want " + std::to_string(want),
            got == want);
    }
    int faces = 0, edges = 0;
    double volume = 0, area = 0, mass = 0;
    std::array<double, 3> com{0, 0, 0};
    std::array<double, 3> bmin{1e300, 1e300, 1e300};
    std::array<double, 3> bmax{-1e300, -1e300, -1e300};
    bool water = true;
    for (const auto& b : bodies) {
        volume += b.value("volume", 0.0);
        area += b.value("surface_area", 0.0);
        mass += b.value("mass", 0.0);
        faces += b.value("face_count", 0);
        edges += b.value("edge_count", 0);
        water = water && b.value("watertight", false);
        if (b.contains("bbox")) {
            auto mn = b["bbox"]["min"];
            auto mx = b["bbox"]["max"];
            for (int i = 0; i < 3; ++i) {
                bmin[i] = std::min(bmin[i], mn[i].get<double>());
                bmax[i] = std::max(bmax[i], mx[i].get<double>());
            }
        }
        if (b.contains("centre_of_mass")) {
            auto c = b["centre_of_mass"];
            com[0] += c[0].get<double>() * b.value("volume", 0.0);
            com[1] += c[1].get<double>() * b.value("volume", 0.0);
            com[2] += c[2].get<double>() * b.value("volume", 0.0);
        }
    }
    if (volume > 0) {
        com[0] /= volume;
        com[1] /= volume;
        com[2] /= volume;
    }
    auto chk_num = [&](const char* key, double got, bool rel) {
        if (!spec.contains(key)) return;
        const double want = spec[key].get<double>();
        const bool pass = rel ? near(got, want, abs_tol, rel_tol) : near(got, want, abs_tol, 0.0);
        std::ostringstream msg;
        msg << key << " got " << got << " want " << want;
        add(key, msg.str(), pass);
    };
    chk_num("volume", volume, true);
    chk_num("surface_area", area, true);
    chk_num("mass", mass, true);
    if (spec.contains("faces"))
        add("faces", "face count", faces == spec["faces"].get<int>());
    if (spec.contains("edges"))
        add("edges", "edge count", edges == spec["edges"].get<int>());
    if (spec.contains("watertight"))
        add("watertight", water ? "closed solid" : "open or invalid shell",
            water == spec["watertight"].get<bool>());
    if (spec.contains("bbox") && spec["bbox"].is_array() && spec["bbox"].size() == 6) {
        const auto& w = spec["bbox"];
        bool pass = true;
        for (int i = 0; i < 3; ++i) {
            pass = pass && near(bmin[i], w[i].get<double>(), abs_tol, 0);
            pass = pass && near(bmax[i], w[i + 3].get<double>(), abs_tol, 0);
        }
        add("bbox", "axis-aligned bounds", pass);
    }
    if (spec.contains("com") && spec["com"].is_array() && spec["com"].size() == 3) {
        bool pass = true;
        for (int i = 0; i < 3; ++i) pass = pass && near(com[i], spec["com"][i].get<double>(), abs_tol, 0);
        add("com", "centre of mass", pass);
    }
    auto probe = [&](const char* key, bool want_in) {
        if (!spec.contains(key)) return;
        for (const auto& pt : spec[key]) {
            gp_Pnt p(pt[0].get<double>(), pt[1].get<double>(), pt[2].get<double>());
            bool inside = false;
            for (const auto& bid : doc.body_ids()) {
                const Body* b = doc.body(bid);
                if (b && point_in_body(b->shape, p)) {
                    inside = true;
                    break;
                }
            }
            add(key, want_in ? "point should be inside" : "point should be outside",
                inside == want_in);
        }
    };
    probe("points_inside", true);
    probe("points_outside", false);
    if (spec.contains("print") && !doc.body_ids().empty()) {
        auto report = print_analyze(doc, doc.body_ids().front());
        const auto& ps = spec["print"];
        if (ps.contains("min_wall")) {
            add("print.min_wall", "min wall", report.min_wall + 1e-9 >= ps["min_wall"].get<double>());
        }
        add("print.fits_bed", report.fits_bed ? "fits bed" : "does not fit bed", report.fits_bed);
        add("print.overhang", "overhang area", report.overhang_ok);
        if (ps.contains("clearance_min")) {
            auto pairs = print_check_clearance(doc);
            double dmin = 1e9;
            for (const auto& p : pairs) dmin = std::min(dmin, p.distance_mm);
            if (pairs.empty()) dmin = 0.0;
            add("print.clearance_min", "min pair clearance",
                dmin + 1e-9 >= ps["clearance_min"].get<double>());
        }
        nlohmann::json thin = nlohmann::json::array();
        for (const auto& id : report.thin_faces) thin.push_back(id.str());
        out["print"] = {{"min_wall", report.min_wall},
                        {"overhang_area", report.overhang_area},
                        {"support_area_pct", report.support_area_pct},
                        {"fits_bed", report.fits_bed},
                        {"thin_faces", thin},
                        {"digest", report.digest}};
    }
    if (spec.contains("manifold")) {
        const auto& ms = spec["manifold"];
        EntityId bid;
        std::vector<ManifoldPort> ports;
        for (const auto& f : doc.graph().timeline()) {
            if (!f.params.is_object() || !f.params.contains("recipe") ||
                !f.params["recipe"].is_string() || f.params["recipe"].get<std::string>() != "manifold")
                continue;
            bid = f.output_body;
            if (f.params.contains("ports") && f.params["ports"].is_array()) {
                for (const auto& pj : f.params["ports"]) {
                    ManifoldPort p;
                    p.name = pj.value("name", "");
                    p.role = pj.value("role", "");
                    p.thread = pj.value("thread", "");
                    p.radius_mm = pj.value("radius_mm", 3.0);
                    p.depth_mm = pj.value("depth_mm", 12.0);
                    if (pj.contains("origin") && pj["origin"].is_array() && pj["origin"].size() >= 3)
                        p.origin = {pj["origin"][0].get<double>(), pj["origin"][1].get<double>(),
                                    pj["origin"][2].get<double>()};
                    if (pj.contains("axis") && pj["axis"].is_array() && pj["axis"].size() >= 3)
                        p.axis = {pj["axis"][0].get<double>(), pj["axis"][1].get<double>(),
                                  pj["axis"][2].get<double>()};
                    if (pj.contains("probe") && pj["probe"].is_array() && pj["probe"].size() >= 3)
                        p.probe = {pj["probe"][0].get<double>(), pj["probe"][1].get<double>(),
                                   pj["probe"][2].get<double>()};
                    ports.push_back(p);
                }
            }
            break;
        }
        ManifoldCheck chk;
        const bool ran = !bid.is_null() &&
                         check_manifold_channels(doc, bid, ports, doc.active_fit_profile().nozzle_mm,
                                                 &chk, nullptr);
        if (ms.contains("connected")) {
            add("manifold.connected", chk.message.empty() ? "ports reach gallery" : chk.message,
                ran && chk.connected == ms["connected"].get<bool>());
        }
        if (ms.contains("min_wall_mm")) {
            add("manifold.min_wall", "wall to channel",
                ran && chk.min_wall_mm + 1e-9 >= ms["min_wall_mm"].get<double>());
        }
        out["manifold"] = {{"connected", chk.connected},
                           {"min_wall_mm", chk.min_wall_mm},
                           {"code", chk.code}};
    }
    out["diffs"] = diffs;
    std::ostringstream en;
    for (const auto& d : diffs) {
        if (!d["ok"].get<bool>()) {
            if (en.tellp() > 0) en << "; ";
            en << d["message"].get<std::string>();
        }
    }
    out["message"] = en.str();
    out["pass"] = out["ok"];
    return out;
}

}  // namespace sx
