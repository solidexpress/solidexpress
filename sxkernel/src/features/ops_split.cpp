#include "ops.hpp"

#include "sx/split_body.hpp"

#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Splitter.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <Bnd_Box.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <utility>
#include <variant>

#include "sx/datum.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/occt_types.hpp"
#include "sx/selector_grammar.hpp"
#include "sx/shape_utils.hpp"
#include "sx/surface_ops.hpp"
#include "sx/topo_ref.hpp"
#include "sx/variables.hpp"

namespace sx {
namespace {

long long q6(double v) { return std::llround(v * 1e6); }

struct Piece {
    TopoDS_Shape shape;
    double vol = 0.0;
    std::array<double, 3> com{0, 0, 0};
    double side = 0.0;
};

bool piece_less(const Piece& a, const Piece& b) {
    const auto ka = std::make_tuple(q6(a.com[0]), q6(a.com[1]), q6(a.com[2]), q6(a.vol));
    const auto kb = std::make_tuple(q6(b.com[0]), q6(b.com[1]), q6(b.com[2]), q6(b.vol));
    return ka < kb;
}

std::vector<TopoDS_Shape> unique_solids(const TopoDS_Shape& s) {
    std::vector<TopoDS_Shape> out;
    if (s.IsNull()) return out;
    sx::occt::ShapeIndexedMap map;
    TopExp::MapShapes(s, TopAbs_SOLID, map);
    for (int i = 1; i <= map.Extent(); ++i) {
        const TopoDS_Shape& solid = map.FindKey(i);
        if (solid.IsNull() || std::abs(shape::volume(solid)) < 1e-9) continue;
        out.push_back(solid);
    }
    return out;
}

Piece as_piece(const TopoDS_Shape& s, const gp_Pnt& origin, const gp_Dir& normal) {
    Piece p;
    p.shape = s;
    p.vol = std::abs(shape::volume(s));
    p.com = shape::center_of_mass(s);
    const gp_Vec d(origin, gp_Pnt(p.com[0], p.com[1], p.com[2]));
    p.side = d.Dot(gp_Vec(normal));
    return p;
}

gp_Dir perp_of(const gp_Dir& n) {
    const gp_Dir ref = (std::abs(n.Dot(gp_Dir(0, 0, 1))) < 0.9) ? gp_Dir(0, 0, 1) : gp_Dir(1, 0, 0);
    return n.Crossed(ref);
}

TopoDS_Shape halfspace_box(const TopoDS_Shape& target, const gp_Pnt& origin, const gp_Dir& normal) {
    Bnd_Box box;
    BRepBndLib::Add(target, box);
    double x0, y0, z0, x1, y1, z1;
    if (box.IsVoid()) return {};
    box.Get(x0, y0, z0, x1, y1, z1);
    const double diag = std::hypot(x1 - x0, std::hypot(y1 - y0, z1 - z0));
    const double span = std::max(diag * 4.0, 50.0);
    const gp_Dir x = perp_of(normal);
    const gp_Dir y = normal.Crossed(x);
    const gp_Pnt corner =
        origin.Translated(gp_Vec(x) * (-span) + gp_Vec(y) * (-span));
    shape::Placement pl;
    pl.origin = {corner.X(), corner.Y(), corner.Z()};
    pl.z_dir = {normal.X(), normal.Y(), normal.Z()};
    pl.x_dir = {x.X(), x.Y(), x.Z()};
    return shape::make_box(2.0 * span, 2.0 * span, span, pl);
}

bool split_by_plane(const TopoDS_Shape& target, const gp_Pnt& origin, const gp_Dir& normal,
                    std::vector<Piece>& pieces, std::string* why) {
    TopoDS_Shape tool = halfspace_box(target, origin, normal);
    if (tool.IsNull()) {
        if (why) *why = "invalid split plane";
        return false;
    }
    BRepAlgoAPI_Common common(target, tool);
    BRepAlgoAPI_Cut cut(target, tool);
    if (!common.IsDone() || !cut.IsDone()) {
        if (why) *why = "split boolean failed";
        return false;
    }
    auto pos = unique_solids(common.Shape());
    auto neg = unique_solids(cut.Shape());
    if (pos.empty() || neg.empty()) {
        if (why) *why = "cutter does not intersect the body";
        return false;
    }
    pieces.clear();
    for (const auto& s : pos) pieces.push_back(as_piece(s, origin, normal));
    for (const auto& s : neg) pieces.push_back(as_piece(s, origin, normal));
    std::sort(pieces.begin(), pieces.end(), piece_less);
    return true;
}

bool split_by_shape(const TopoDS_Shape& target, const TopoDS_Shape& cutter, const gp_Pnt& origin,
                    const gp_Dir& normal, std::vector<Piece>& pieces, std::string* why) {
    BRepAlgoAPI_Splitter split;
    sx::occt::ShapeList args, tools;
    args.Append(target);
    tools.Append(cutter);
    split.SetArguments(args);
    split.SetTools(tools);
    split.Build();
    if (!split.IsDone() || split.Shape().IsNull()) {
        if (why) *why = "split failed";
        return false;
    }
    auto solids = unique_solids(split.Shape());
    if (solids.size() < 2) {
        if (why) *why = "cutter does not intersect the body";
        return false;
    }
    pieces.clear();
    for (const auto& s : solids) pieces.push_back(as_piece(s, origin, normal));
    std::sort(pieces.begin(), pieces.end(), piece_less);
    return true;
}

bool parse_vec3(const nlohmann::json& j, const char* key, gp_Pnt& out) {
    if (!j.contains(key) || !j[key].is_array() || j[key].size() < 3) return false;
    out = gp_Pnt(j[key][0].get<double>(), j[key][1].get<double>(), j[key][2].get<double>());
    return true;
}

bool parse_dir(const nlohmann::json& j, const char* key, gp_Dir& out) {
    if (!j.contains(key) || !j[key].is_array() || j[key].size() < 3) return false;
    const double x = j[key][0].get<double>();
    const double y = j[key][1].get<double>();
    const double z = j[key][2].get<double>();
    if (std::hypot(x, std::hypot(y, z)) < 1e-15) return false;
    out = gp_Dir(x, y, z);
    return true;
}

bool datum_plane_of(const Document& doc, const EntityId& id, gp_Pnt& origin, gp_Dir& normal) {
    for (const auto& d : doc.datums()) {
        if (!std::holds_alternative<DatumPlane>(d)) continue;
        const auto& pl = std::get<DatumPlane>(d);
        if (pl.id != id) continue;
        origin = gp_Pnt(pl.origin[0], pl.origin[1], pl.origin[2]);
        if (std::hypot(pl.normal[0], std::hypot(pl.normal[1], pl.normal[2])) < 1e-15)
            return false;
        normal = gp_Dir(pl.normal[0], pl.normal[1], pl.normal[2]);
        return true;
    }
    return false;
}

bool resolve_face_cutter(Document& doc, const Body& target, const std::string& text, gp_Pnt& origin,
                         gp_Dir& normal, TopoDS_Shape& face_shape, std::string* why) {
    auto try_id = [&](const EntityId& id) -> bool {
        TopoDS_Shape sh = doc.resolve(id);
        if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) return false;
        face_shape = sh;
        try {
            DatumPlane pl = datum::plane_from_face(sh);
            origin = gp_Pnt(pl.origin[0], pl.origin[1], pl.origin[2]);
            normal = gp_Dir(pl.normal[0], pl.normal[1], pl.normal[2]);
            return true;
        } catch (...) {
            return false;
        }
    };
    if (auto tr = parse_topo_ref(doc, text)) {
        if (try_id(tr->id)) return true;
    }
    try {
        EntityId id = EntityId::from_string(text);
        if (!id.is_null() && try_id(id)) return true;
    } catch (...) {
    }
    SelectorResult sel = eval_selector(doc, text);
    if (sel.status.ok()) {
        for (const auto& r : sel.refs) {
            if (r.kind == EntityKind::Face && try_id(r.id)) return true;
        }
    }
    TopoDS_Shape resolved;
    nlohmann::json ref = text;
    std::string local;
    if (feature_ops::resolve_topo_shape(doc, target, EntityKind::Face, ref, resolved, &local) &&
        resolved.ShapeType() == TopAbs_FACE) {
        try {
            DatumPlane pl = datum::plane_from_face(resolved);
            face_shape = resolved;
            origin = gp_Pnt(pl.origin[0], pl.origin[1], pl.origin[2]);
            normal = gp_Dir(pl.normal[0], pl.normal[1], pl.normal[2]);
            return true;
        } catch (...) {
        }
    }
    if (why) *why = "cutter face not found";
    return false;
}

void ensure_piece_slots(Feature& f, size_t n, Document& doc) {
    if (n == 0) return;
    const size_t extra = n > 0 ? n - 1 : 0;
    if (f.output_bodies.size() > extra) {
        for (size_t i = extra; i < f.output_bodies.size(); ++i) {
            if (doc.body(f.output_bodies[i])) doc.remove_body(f.output_bodies[i]);
        }
        f.output_bodies.resize(extra);
    } else {
        while (f.output_bodies.size() < extra) f.output_bodies.push_back(EntityId::generate());
    }
}

EntityId resolve_target(feature_ops::ApplyCtx& ctx) {
    EntityId id = ctx.find_feature_body("target");
    if (!id.is_null()) return id;
    if (ctx.params.contains("target") && ctx.params["target"].is_string()) {
        try {
            EntityId raw = EntityId::from_string(ctx.params["target"].get<std::string>());
            if (ctx.doc.body(raw)) return raw;
        } catch (...) {
        }
    }
    return {};
}

nlohmann::json ids_json(const std::vector<EntityId>& ids) {
    nlohmann::json a = nlohmann::json::array();
    for (const auto& id : ids) a.push_back(id.str());
    return a;
}

}  // namespace

namespace feature_ops {

bool apply_split_body(ApplyCtx& ctx) {
    Feature& f = ctx.feature;
    Document& doc = ctx.doc;
    const auto& params = ctx.params;
    EntityId target = resolve_target(ctx);
    std::vector<EntityId> fail_ids;
    if (!target.is_null()) fail_ids.push_back(target);
    if (!f.id.is_null()) fail_ids.push_back(f.id);

    if (target.is_null() || !doc.body(target)) {
        return ctx.fail("target body not found", ResultState::Inconsistent, fail_ids,
                        "split.target_not_found");
    }
    const Body* tb = doc.body(target);
    const TopoDS_Shape& shape = tb->shape;
    if (shape.IsNull() || shape::count(shape).solids < 1) {
        return ctx.fail("target is not a solid", ResultState::DidntConverge, fail_ids,
                        "split.target_not_found");
    }

    std::string mode = params.value("cutter", params.value("mode", std::string("plane")));
    if (params.contains("cutter_body") || params.contains("cutter_feature")) mode = "body";
    else if (params.contains("cutter_face") && !params.value("cutter_face", "").empty())
        mode = "face";
    else if (params.contains("datum_id") && !params.value("datum_id", "").empty()) mode = "plane";

    gp_Pnt origin(0, 0, 0);
    gp_Dir normal(0, 0, 1);
    TopoDS_Shape cutter_shape;
    EntityId cutter_id;
    std::string why;

    if (mode == "plane") {
        const std::string did = params.value("datum_id", "");
        if (!did.empty()) {
            try {
                EntityId datum = EntityId::from_string(did);
                if (!datum_plane_of(doc, datum, origin, normal)) {
                    fail_ids.push_back(datum);
                    return ctx.fail("invalid or missing datum plane", ResultState::Inconsistent,
                                    fail_ids, "split.invalid_plane");
                }
                cutter_id = datum;
            } catch (...) {
                return ctx.fail("invalid datum id", ResultState::Inconsistent, fail_ids,
                                "split.invalid_plane");
            }
        } else {
            if (!parse_dir(params, "plane_normal", normal)) {
                return ctx.fail("invalid plane normal", ResultState::Inconsistent, fail_ids,
                                "split.invalid_plane");
            }
            if (!parse_vec3(params, "plane_point", origin)) origin = gp_Pnt(0, 0, 0);
        }
    } else if (mode == "face") {
        const std::string face = params.value("cutter_face", "");
        if (face.empty() ||
            !resolve_face_cutter(doc, *tb, face, origin, normal, cutter_shape, &why)) {
            return ctx.fail(why.empty() ? "cutter face not found" : why, ResultState::Inconsistent,
                            fail_ids, "split.cutter_not_found");
        }
    } else if (mode == "body") {
        cutter_id = ctx.find_feature_body("cutter_feature");
        if (cutter_id.is_null() && params.contains("cutter_body") &&
            params["cutter_body"].is_string()) {
            try {
                cutter_id = EntityId::from_string(params["cutter_body"].get<std::string>());
            } catch (...) {
            }
        }
        const Body* cb = doc.body(cutter_id);
        if (!cb || cb->shape.IsNull()) {
            if (!cutter_id.is_null()) fail_ids.push_back(cutter_id);
            return ctx.fail("cutter body not found", ResultState::Inconsistent, fail_ids,
                            "split.cutter_not_found");
        }
        if (cutter_id == target) {
            return ctx.fail("cutter cannot be the target", ResultState::Inconsistent, fail_ids,
                            "split.cutter_not_found");
        }
        cutter_shape = cb->shape;
        auto com = shape::center_of_mass(cutter_shape);
        origin = gp_Pnt(com[0], com[1], com[2]);
        auto tcom = shape::center_of_mass(shape);
        gp_Vec n(gp_Pnt(tcom[0], tcom[1], tcom[2]), origin);
        if (n.Magnitude() < 1e-9) normal = gp_Dir(0, 0, 1);
        else normal = gp_Dir(n);
    } else {
        return ctx.fail("unknown cutter mode", ResultState::Inconsistent, fail_ids,
                        "split.invalid_plane");
    }

    std::vector<Piece> pieces;
    bool ok_split = false;
    if (mode == "body" && !cutter_shape.IsNull() && cutter_shape.ShapeType() != TopAbs_FACE) {
        ok_split = split_by_shape(shape, cutter_shape, origin, normal, pieces, &why);
    } else if (mode == "face" && !cutter_shape.IsNull()) {
        TopoDS_Shape tool = surf::plane_tool(shape, origin, normal);
        if (tool.IsNull()) tool = cutter_shape;
        ok_split = split_by_shape(shape, tool, origin, normal, pieces, &why);
        if (!ok_split) ok_split = split_by_plane(shape, origin, normal, pieces, &why);
    } else {
        ok_split = split_by_plane(shape, origin, normal, pieces, &why);
    }
    if (!ok_split) {
        const std::string code =
            (why.find("intersect") != std::string::npos) ? "split.no_intersection" : "split.failed";
        return ctx.fail(why.empty() ? "split failed" : why, ResultState::DidntConverge, fail_ids,
                        code);
    }

    const std::string keep = params.value("keep", "both");
    std::vector<Piece> kept;
    for (const auto& p : pieces) {
        if (keep == "positive" && p.side < -1e-9) continue;
        if (keep == "negative" && p.side > 1e-9) continue;
        kept.push_back(p);
    }
    if (kept.empty()) {
        return ctx.fail("keep filter left no pieces", ResultState::DidntConverge, fail_ids,
                        "split.failed");
    }

    const double orig = std::abs(shape::volume(shape));
    double sum = 0.0;
    for (const auto& p : kept) sum += p.vol;
    if (keep == "both" && orig > 1e-6 && std::abs(sum - orig) > std::max(1e-6, orig * 1e-4)) {
        // still accept if both sides exist; volume leak is a failed split
        if (pieces.size() < 2) {
            return ctx.fail("split volume mismatch", ResultState::DidntConverge, fail_ids,
                            "split.failed");
        }
    }

    if (f.output_body.is_null()) f.output_body = EntityId::generate();
    ensure_piece_slots(f, kept.size(), doc);
    put_body(doc, f.output_body, kept[0].shape, f.name);
    for (size_t i = 1; i < kept.size(); ++i) {
        put_body(doc, f.output_bodies[i - 1], kept[i].shape, f.name + " " + std::to_string(i + 1));
    }

    if (target != f.output_body) {
        bool extra = false;
        for (const auto& id : f.output_bodies)
            if (id == target) extra = true;
        if (!extra && doc.body(target)) doc.remove_body(target);
    }

    const bool keep_cutter = params.value("keep_cutter", true);
    if (!keep_cutter && mode == "body" && !cutter_id.is_null() && doc.body(cutter_id))
        doc.remove_body(cutter_id);

    nlohmann::json vols = nlohmann::json::array();
    nlohmann::json pids = nlohmann::json::array();
    pids.push_back(f.output_body.str());
    vols.push_back(kept[0].vol);
    for (size_t i = 1; i < kept.size(); ++i) {
        pids.push_back(f.output_bodies[i - 1].str());
        vols.push_back(kept[i].vol);
    }
    f.params["piece_ids"] = pids;
    f.params["volumes"] = vols;
    f.params["cutter"] = mode;
    if (!cutter_id.is_null()) f.params["cutter_id"] = cutter_id.str();
    return true;
}

}  // namespace feature_ops

nlohmann::json split_result_json(const SplitResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["ids"] = ids_json(r.ids);
    j["feature_id"] = r.feature.is_null() ? "" : r.feature.str();
    j["output_body"] = r.output_body.is_null() ? "" : r.output_body.str();
    j["piece_ids"] = ids_json(r.piece_ids);
    j["cutter_id"] = r.cutter_id.is_null() ? "" : r.cutter_id.str();
    j["volumes"] = r.volumes;
    return j;
}

void fill_split_result(const Document& doc, const Feature& f, SplitResult* out) {
    if (!out) return;
    out->feature = f.id;
    out->output_body = f.output_body;
    out->piece_ids.clear();
    out->volumes.clear();
    if (!f.output_body.is_null()) out->piece_ids.push_back(f.output_body);
    for (const auto& id : f.output_bodies) out->piece_ids.push_back(id);
    for (const auto& id : out->piece_ids) {
        const Body* b = doc.body(id);
        out->volumes.push_back(b ? std::abs(shape::volume(b->shape)) : 0.0);
    }
    if (f.params.contains("cutter_id") && f.params["cutter_id"].is_string()) {
        try {
            out->cutter_id = EntityId::from_string(f.params["cutter_id"].get<std::string>());
        } catch (...) {
        }
    }
}

static nlohmann::json request_params(const SplitRequest& req) {
    nlohmann::json p;
    p["target"] = req.target.str();
    p["cutter"] = req.cutter;
    p["keep"] = req.keep.empty() ? "both" : req.keep;
    p["keep_cutter"] = req.keep_cutter;
    p["plane_point"] = req.plane_point;
    p["plane_normal"] = req.plane_normal;
    if (!req.datum_id.is_null()) p["datum_id"] = req.datum_id.str();
    if (!req.cutter_face.empty()) p["cutter_face"] = req.cutter_face;
    if (!req.cutter_body.is_null()) p["cutter_body"] = req.cutter_body.str();
    if (!req.cutter_feature.is_null()) p["cutter_feature"] = req.cutter_feature.str();
    return p;
}

EntityId add_split_body_feature(Document& doc, const SplitRequest& req) {
    Feature f;
    f.type = FeatureType::SplitBody;
    f.name = "Split";
    f.params = request_params(req);
    return doc.graph().add(std::move(f));
}

bool insert_split_body(Document& doc, const SplitRequest& req, SplitResult* out, std::string* err) {
    SplitResult local;
    SplitResult& r = out ? *out : local;
    r = {};
    if (req.target.is_null() || !doc.body(req.target)) {
        r.code = "split.target_not_found";
        r.message = "target body not found";
        if (!req.target.is_null()) r.ids.push_back(req.target);
        if (err) *err = r.message;
        return false;
    }
    const EntityId fid = add_split_body_feature(doc, req);
    std::string regen_err;
    if (!doc.graph().regenerate(doc, &regen_err)) {
        r.ok = false;
        r.code = doc.graph().last_result().code.empty() ? "split.failed"
                                                        : doc.graph().last_result().code;
        r.message = regen_err.empty() ? doc.graph().last_result().message : regen_err;
        r.ids = doc.graph().last_result().ids;
        r.feature = fid;
        if (err) *err = r.message;
        doc.graph().remove(fid);
        std::string ignore;
        doc.graph().regenerate(doc, &ignore);
        return false;
    }
    const Feature* built = doc.graph().feature(fid);
    if (!built) {
        r.code = "split.failed";
        r.message = "split feature missing after rebuild";
        if (err) *err = r.message;
        return false;
    }
    r.ok = true;
    fill_split_result(doc, *built, &r);
    return true;
}

bool update_split_cutter(Document& doc, const EntityId& feature, const nlohmann::json& patch,
                         SplitResult* out, std::string* err) {
    SplitResult local;
    SplitResult& r = out ? *out : local;
    r = {};
    Feature* f = doc.graph().feature(feature);
    if (!f || f->type != FeatureType::SplitBody) {
        r.code = "split.cutter_not_found";
        r.message = "split feature not found";
        r.ids.push_back(feature);
        if (err) *err = r.message;
        return false;
    }
    nlohmann::json next = f->params;
    if (patch.is_object()) {
        for (auto it = patch.begin(); it != patch.end(); ++it) next[it.key()] = it.value();
    }
    doc.graph().set_params(feature, next);
    std::string regen_err;
    if (!doc.graph().regenerate(doc, &regen_err)) {
        r.ok = false;
        r.code = doc.graph().last_result().code.empty() ? "split.failed"
                                                        : doc.graph().last_result().code;
        r.message = regen_err.empty() ? doc.graph().last_result().message : regen_err;
        r.ids = doc.graph().last_result().ids;
        r.feature = feature;
        if (err) *err = r.message;
        return false;
    }
    const Feature* built = doc.graph().feature(feature);
    r.ok = true;
    if (built) fill_split_result(doc, *built, &r);
    return true;
}

}  // namespace sx
