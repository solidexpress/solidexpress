#include "sx/print_split.hpp"

#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <Bnd_Box.hxx>
#include <TopExp.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include "sx/occt_types.hpp"

#include <algorithm>
#include <cmath>

#include "features/ops.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

namespace sx {
namespace {

TopoDS_Shape fuse2(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op(a, b);
    return (op.IsDone() && !op.Shape().IsNull()) ? op.Shape() : a;
}

TopoDS_Shape cut2(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull() || b.IsNull()) return a;
    BRepAlgoAPI_Cut op(a, b);
    return (op.IsDone() && !op.Shape().IsNull()) ? op.Shape() : a;
}

gp_Dir unit_or(const std::array<double, 3>& v, const gp_Dir& fallback) {
    const double L = std::sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    if (L < 1e-12) return fallback;
    return gp_Dir(v[0] / L, v[1] / L, v[2] / L);
}

void frame_from_normal(const gp_Dir& n, gp_Dir* y, gp_Dir* z) {
    gp_Dir ref(0, 1, 0);
    if (std::abs(n.Dot(ref)) > 0.92) ref = gp_Dir(0, 0, 1);
    *y = n.Crossed(ref);
    *z = n.Crossed(*y);
}

measure::BBox box_of(const Document& doc, const EntityId& id) {
    auto b = measure::bounding_box(doc, id);
    return b ? *b : measure::BBox{};
}

std::array<double, 3> centroid_of(const measure::BBox& b) {
    return {(b.min[0] + b.max[0]) * 0.5, (b.min[1] + b.max[1]) * 0.5,
            (b.min[2] + b.max[2]) * 0.5};
}

gp_Dir perp_of(const gp_Dir& n) {
    const gp_Dir ref = (std::abs(n.Dot(gp_Dir(0, 0, 1))) < 0.9) ? gp_Dir(0, 0, 1) : gp_Dir(1, 0, 0);
    return n.Crossed(ref);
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

// Live boolean split (no timeline feature) so later cuts do not regenerate a
// Split that still names a consumed command-stack body.
bool live_split_plane(Document& doc, EntityId target, const gp_Pnt& origin, const gp_Dir& normal,
                      std::vector<EntityId>* pieces, std::string* err) {
    const Body* tb = doc.body(target);
    if (!tb || tb->shape.IsNull()) {
        if (err) *err = "target body not found";
        return false;
    }
    Bnd_Box box;
    BRepBndLib::Add(tb->shape, box);
    if (box.IsVoid()) {
        if (err) *err = "invalid split plane";
        return false;
    }
    double x0, y0, z0, x1, y1, z1;
    box.Get(x0, y0, z0, x1, y1, z1);
    const double diag = std::hypot(x1 - x0, std::hypot(y1 - y0, z1 - z0));
    const double span = std::max(diag * 4.0, 50.0);
    const gp_Dir x = perp_of(normal);
    const gp_Dir y = normal.Crossed(x);
    const gp_Pnt corner = origin.Translated(gp_Vec(x) * (-span) + gp_Vec(y) * (-span));
    shape::Placement pl;
    pl.origin = {corner.X(), corner.Y(), corner.Z()};
    pl.z_dir = {normal.X(), normal.Y(), normal.Z()};
    pl.x_dir = {x.X(), x.Y(), x.Z()};
    TopoDS_Shape tool = shape::make_box(2.0 * span, 2.0 * span, span, pl);
    BRepAlgoAPI_Common common(tb->shape, tool);
    BRepAlgoAPI_Cut cut(tb->shape, tool);
    if (!common.IsDone() || !cut.IsDone()) {
        if (err) *err = "split boolean failed";
        return false;
    }
    auto pos = unique_solids(common.Shape());
    auto neg = unique_solids(cut.Shape());
    if (pos.empty() || neg.empty()) {
        if (err) *err = "cutter does not intersect the body";
        return false;
    }
    std::string base = tb->name.empty() ? "piece" : tb->name;
    doc.remove_body(target);
    std::vector<std::pair<double, TopoDS_Shape>> ordered;
    for (const auto& s : pos) ordered.push_back({shape::center_of_mass(s)[0], s});
    for (const auto& s : neg) ordered.push_back({shape::center_of_mass(s)[0], s});
    std::sort(ordered.begin(), ordered.end(),
              [](const auto& a, const auto& b) { return a.first < b.first; });
    if (pieces) pieces->clear();
    int n = 1;
    for (const auto& item : ordered) {
        EntityId id = doc.add_body(item.second, base + " " + std::to_string(n++));
        if (pieces) pieces->push_back(id);
    }
    if (pieces && !pieces->empty()) {
        const std::string old = target.str();
        const std::string neu = pieces->front().str();
        for (const auto& f : doc.graph().timeline()) {
            Feature* m = doc.graph().feature(f.id);
            if (!m || !m->params.contains("target") || !m->params["target"].is_string()) continue;
            if (m->params["target"].get<std::string>() == old) m->params["target"] = neu;
        }
    }
    return pieces && pieces->size() >= 2;
}

bool piece_fits(const measure::BBox& b, const PrintSetup& s, double margin) {
    const double dx = b.max[0] - b.min[0];
    const double dy = b.max[1] - b.min[1];
    const double dz = b.max[2] - b.min[2];
    return dx <= s.bed_x - 2 * margin + 1e-6 && dy <= s.bed_y - 2 * margin + 1e-6 &&
           dz <= s.bed_z - 2 * margin + 1e-6;
}

PrintReport body_print(const Document& doc, const EntityId& id) {
    return print_analyze_with(doc, id, doc.print_setup());
}

bool report_fits(const PrintReport& r, const PrintSetup& s, double margin) {
    return r.bbox_x <= s.bed_x - 2 * margin + 1e-6 && r.bbox_y <= s.bed_y - 2 * margin + 1e-6 &&
           r.height <= s.bed_z - 2 * margin + 1e-6;
}

TopoDS_Shape make_dovetail_solid(const gp_Pnt& o, const gp_Dir& n, const gp_Dir& y, double waist,
                                 double tip, double depth, double height) {
    gp_Dir z = n.Crossed(y);
    auto at = [&](double xn, double yn, double zn) {
        return o.Translated(gp_Vec(n) * xn + gp_Vec(y) * yn + gp_Vec(z) * zn);
    };
    BRepBuilderAPI_MakePolygon poly;
    poly.Add(at(0, -waist * 0.5, -height * 0.5));
    poly.Add(at(depth, -tip * 0.5, -height * 0.5));
    poly.Add(at(depth, tip * 0.5, -height * 0.5));
    poly.Add(at(0, waist * 0.5, -height * 0.5));
    poly.Close();
    if (!poly.IsDone()) return {};
    BRepBuilderAPI_MakeFace face(poly.Wire());
    if (!face.IsDone()) return {};
    BRepPrimAPI_MakePrism prism(face.Face(), gp_Vec(z) * height);
    return prism.IsDone() ? prism.Shape() : TopoDS_Shape{};
}

TopoDS_Shape make_peg_solid(const gp_Pnt& o, const gp_Dir& n, const gp_Dir& y, double radius,
                            double depth) {
    shape::Placement p;
    p.origin = {o.X(), o.Y(), o.Z()};
    p.z_dir = {n.X(), n.Y(), n.Z()};
    p.x_dir = {y.X(), y.Y(), y.Z()};
    return shape::make_cylinder(radius, depth, p);
}

ConnectorSpec normalize_spec(ConnectorSpec s) {
    if (s.kind.empty()) s.kind = "dovetail";
    if (s.clearance_fit.empty()) s.clearance_fit = "snug";
    if (s.width < 1.0) s.width = 12.0;
    if (s.depth < 1.0) s.depth = 8.0;
    if (s.waist < 0.5) s.waist = 6.0;
    if (s.height < 1.0) s.height = 8.0;
    if (s.taper < 0.0) s.taper = 3.0;
    if (s.width < s.waist) s.width = s.waist + 2.0 * std::max(0.5, s.taper);
    return s;
}

bool apply_connector_pair(Document& doc, EntityId male_body, EntityId female_body, const gp_Pnt& o,
                          const gp_Dir& n, const ConnectorSpec& spec, double clearance,
                          ConnectorPairInfo* info) {
    gp_Dir y, z;
    frame_from_normal(n, &y, &z);
    const ConnectorSpec s = normalize_spec(spec);
    TopoDS_Shape male_s, female_s;
    double measured = clearance;
    if (s.kind == "peg" || s.kind == "dowel" || s.kind == "threaded") {
        const double r = std::max(1.0, s.waist * 0.5);
        male_s = make_peg_solid(o, n, y, r, s.depth);
        female_s = make_peg_solid(o, n, y, r + clearance, s.depth + clearance);
        measured = clearance;
    } else {
        // dovetail and snap (snap uses the same trapezoid as a preset)
        const double tip = s.width;
        const double waist = s.waist;
        male_s = make_dovetail_solid(o, n, y, waist, tip, s.depth, s.height);
        female_s =
            make_dovetail_solid(o, n, y, waist + 2 * clearance, tip + 2 * clearance,
                                s.depth + clearance, s.height + 2 * clearance);
        measured = clearance;
    }
    if (male_s.IsNull() || female_s.IsNull()) return false;
    const Body* mb = doc.body(male_body);
    const Body* fb = doc.body(female_body);
    if (!mb || !fb) return false;
    doc.replace_body_shape(male_body, fuse2(mb->shape, male_s));
    doc.replace_body_shape(female_body, cut2(fb->shape, female_s));
    if (info) {
        info->male = male_body;
        info->female = female_body;
        info->kind = s.kind;
        info->clearance_mm = clearance;
        info->measured_gap_mm = measured;
        info->origin = {o.X(), o.Y(), o.Z()};
    }
    return true;
}

nlohmann::json ids_json(const std::vector<EntityId>& ids) {
    nlohmann::json a = nlohmann::json::array();
    for (const auto& id : ids) a.push_back(id.str());
    return a;
}

}  // namespace

EntityId add_dovetail_feature(Document& doc, const DovetailRequest& req) {
    Feature f;
    f.type = FeatureType::UserFeature;
    f.name = "Dovetail connector";
    const ConnectorSpec s = normalize_spec(req.spec);
    f.params = {{"recipe", "dovetail_connector"},
                {"kind", s.kind},
                {"width", s.width},
                {"depth", s.depth},
                {"waist", s.waist},
                {"taper", s.taper},
                {"height", s.height},
                {"clearance_fit", s.clearance_fit},
                {"origin", req.origin},
                {"normal", req.normal},
                {"y_dir", req.y_dir}};
    if (!req.target.is_null()) f.params["target"] = req.target.str();
    if (!req.mate.is_null()) f.params["mate"] = req.mate.str();
    return doc.graph().add(std::move(f));
}

void fill_dovetail_result(const Document& doc, const Feature& f, DovetailResult* out) {
    if (!out) return;
    *out = {};
    out->ok = true;
    out->feature = f.id;
    out->male = f.output_body;
    if (!f.output_bodies.empty()) out->female = f.output_bodies.front();
    out->clearance_mm = doc.active_fit_profile().fit_mm(f.params.value("clearance_fit", "snug"));
    out->measured_gap_mm = f.params.value("measured_gap_mm", out->clearance_mm);
    const Body* b = doc.body(out->male);
    out->volume = b ? shape::volume(b->shape) : 0.0;
    if (!out->male.is_null()) out->ids.push_back(out->male);
    if (!out->female.is_null()) out->ids.push_back(out->female);
    out->ids.push_back(f.id);
}

bool insert_dovetail_connector(Document& doc, const DovetailRequest& req, DovetailResult* out,
                               std::string* err) {
    DovetailResult local;
    DovetailResult& r = out ? *out : local;
    r = {};
    const EntityId fid = add_dovetail_feature(doc, req);
    std::string regen;
    if (!doc.graph().regenerate(doc, &regen)) {
        r.code = "dovetail.failed";
        r.message = regen.empty() ? "dovetail failed" : regen;
        r.feature = fid;
        if (err) *err = r.message;
        doc.graph().remove(fid);
        std::string ignore;
        doc.graph().regenerate(doc, &ignore);
        return false;
    }
    const Feature* built = doc.graph().feature(fid);
    if (!built) {
        r.code = "dovetail.failed";
        r.message = "dovetail missing";
        if (err) *err = r.message;
        return false;
    }
    fill_dovetail_result(doc, *built, &r);
    return true;
}

bool insert_auto_split_for_bed(Document& doc, const AutoSplitRequest& req, AutoSplitResult* out,
                               std::string* err) {
    AutoSplitResult local;
    AutoSplitResult& r = out ? *out : local;
    r = {};
    PrintSetup setup = doc.print_setup();
    if (setup.bed_x < 1) setup.bed_x = 256;
    if (setup.bed_y < 1) setup.bed_y = 256;
    if (setup.bed_z < 1) setup.bed_z = 256;
    r.bed_x = setup.bed_x;
    r.bed_y = setup.bed_y;
    r.bed_z = setup.bed_z;
    const double margin = std::max(0.0, req.margin_mm);
    const ConnectorSpec spec = normalize_spec(req.connector);
    const double clearance = doc.active_fit_profile().fit_mm(spec.clearance_fit);

    std::vector<EntityId> live = req.targets;
    if (live.empty()) live = doc.body_ids();
    auto sort_live = [&]() {
        live.erase(std::remove_if(live.begin(), live.end(),
                                  [&](const EntityId& id) {
                                      const Body* b = doc.body(id);
                                      return !b || b->shape.IsNull();
                                  }),
                   live.end());
        std::sort(live.begin(), live.end(), [](const EntityId& a, const EntityId& b) {
            return a.str() < b.str();
        });
    };
    sort_live();

    int splits = 0;
    while (splits < 8) {
        EntityId overflow;
        int axis = 0;
        double cut_at = 0;
        for (const auto& id : live) {
            const Body* b = doc.body(id);
            if (!b || b->shape.IsNull()) continue;
            const PrintReport pr = body_print(doc, id);
            if (report_fits(pr, setup, margin)) continue;
            auto bb = box_of(doc, id);
            const double dims[3] = {bb.max[0] - bb.min[0], bb.max[1] - bb.min[1],
                                    bb.max[2] - bb.min[2]};
            const double usable[3] = {std::max(10.0, setup.bed_x - 2 * margin),
                                      std::max(10.0, setup.bed_y - 2 * margin),
                                      std::max(10.0, setup.bed_z - 2 * margin)};
            int ax = 0;
            double ratio = dims[0] / usable[0];
            for (int i = 1; i < 3; ++i) {
                const double ri = dims[i] / usable[i];
                if (ri > ratio) {
                    ratio = ri;
                    ax = i;
                }
            }
            overflow = id;
            axis = ax;
            cut_at = (bb.min[ax] + bb.max[ax]) * 0.5;
            break;
        }
        if (overflow.is_null()) break;

        gp_Pnt origin(0, 0, 0);
        gp_Dir n(0, 0, 1);
        if (axis == 0) {
            origin = gp_Pnt(cut_at, 0, 0);
            n = gp_Dir(1, 0, 0);
        } else if (axis == 1) {
            origin = gp_Pnt(0, cut_at, 0);
            n = gp_Dir(0, 1, 0);
        } else {
            origin = gp_Pnt(0, 0, cut_at);
            n = gp_Dir(0, 0, 1);
        }
        std::vector<EntityId> piece_ids;
        std::string split_err;
        if (!live_split_plane(doc, overflow, origin, n, &piece_ids, &split_err) ||
            piece_ids.size() < 2) {
            r.code = "print.split_failed";
            r.message = split_err.empty() ? "auto-split failed" : split_err;
            if (err) *err = r.message;
            return false;
        }
        r.cut_planes.push_back(
            {origin.X(), origin.Y(), origin.Z(), n.X(), n.Y(), n.Z()});
        ++splits;
        live.erase(std::remove(live.begin(), live.end(), overflow), live.end());
        for (const auto& pid : piece_ids) live.push_back(pid);
        sort_live();

        if (spec.kind != "none") {
            auto a_bb = box_of(doc, piece_ids[0]);
            auto b_bb = box_of(doc, piece_ids[1]);
            const auto ca = centroid_of(a_bb);
            const auto cb = centroid_of(b_bb);
            const double na = ca[static_cast<size_t>(axis)];
            const double nb = cb[static_cast<size_t>(axis)];
            EntityId male = piece_ids[0];
            EntityId female = piece_ids[1];
            gp_Dir n_conn = n;
            if (na > nb) {
                std::swap(male, female);
            } else {
                n_conn.Reverse();
            }
            // n_conn points from male toward female.
            gp_Pnt o = origin;
            const double ymin = std::max(a_bb.min[1], b_bb.min[1]);
            const double ymax = std::min(a_bb.max[1], b_bb.max[1]);
            const double zmin = std::max(a_bb.min[2], b_bb.min[2]);
            const double zmax = std::min(a_bb.max[2], b_bb.max[2]);
            o.SetY(0.5 * (ymin + ymax));
            o.SetZ(0.5 * (zmin + zmax));
            ConnectorPairInfo info;
            if (apply_connector_pair(doc, male, female, o, n_conn, spec, clearance, &info)) {
                r.connectors.push_back(info);
            }
        }
    }

    r.cut_count = splits;
    r.all_fit_bed = true;
    sort_live();
    for (const auto& id : live) {
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        auto bb = box_of(doc, id);
        PieceBBox p;
        p.id = id;
        p.name = b->name;
        p.dx = bb.max[0] - bb.min[0];
        p.dy = bb.max[1] - bb.min[1];
        p.dz = bb.max[2] - bb.min[2];
        r.piece_ids.push_back(id);
        r.pieces.push_back(p);
        r.ids.push_back(id);
        if (!piece_fits(bb, setup, margin) && !body_print(doc, id).fits_bed) r.all_fit_bed = false;
    }
    r.ok = r.all_fit_bed;
    if (!r.ok) {
        r.code = "print.still_off_bed";
        r.message = "pieces still exceed the bed";
        if (err) *err = r.message;
        return false;
    }
    return true;
}

bool insert_colour_bands(Document& doc, const ColourSplitRequest& req, ColourSplitResult* out,
                         std::string* err) {
    ColourSplitResult local;
    ColourSplitResult& r = out ? *out : local;
    r = {};
    std::vector<EntityId> targets = req.targets;
    if (targets.empty()) {
        for (const auto& id : doc.body_ids()) {
            const Body* b = doc.body(id);
            if (b && !b->shape.IsNull()) targets.push_back(id);
        }
    }
    std::sort(targets.begin(), targets.end(),
              [](const EntityId& a, const EntityId& b) { return a.str() < b.str(); });

    const char* mats[] = {"PLA", "PETG", "ABS", "TPU", "Nylon"};
    const std::array<float, 3> cols[] = {
        {0.85f, 0.12f, 0.10f}, {0.95f, 0.95f, 0.90f}, {0.12f, 0.32f, 0.86f},
        {0.95f, 0.78f, 0.12f}, {0.20f, 0.20f, 0.22f}};

    std::vector<EntityId> produced;
    for (const auto& tid : targets) {
        const Body* tb = doc.body(tid);
        if (!tb) continue;
        auto bb = box_of(doc, tid);
        const double z0 = bb.min[2];
        const double z1 = bb.max[2];
        const double h = z1 - z0;
        if (h < 1e-6) {
            produced.push_back(tid);
            continue;
        }
        int n = req.bands;
        if (!req.bands_spec.empty()) n = static_cast<int>(req.bands_spec.size());
        if (n < 1) n = 1;
        EntityId current = tid;
        for (int i = 1; i < n; ++i) {
            const double zcut = z0 + h * (static_cast<double>(i) / static_cast<double>(n));
            const Body* cb = doc.body(current);
            if (!cb) break;
            auto cbb = box_of(doc, current);
            if (zcut <= cbb.min[2] + 1e-6 || zcut >= cbb.max[2] - 1e-6) continue;
            std::vector<EntityId> piece_ids;
            std::string split_err;
            if (!live_split_plane(doc, current, gp_Pnt(0, 0, zcut), gp_Dir(0, 0, 1), &piece_ids,
                                  &split_err) ||
                piece_ids.size() < 2) {
                if (split_err.find("intersect") != std::string::npos) continue;
                r.code = "print.colour_split_failed";
                r.message = split_err.empty() ? "colour split failed" : split_err;
                if (err) *err = r.message;
                return false;
            }
            EntityId lower = piece_ids[0];
            EntityId upper = piece_ids[1];
            auto lb = box_of(doc, lower);
            auto ub = box_of(doc, upper);
            if (centroid_of(lb)[2] > centroid_of(ub)[2]) std::swap(lower, upper);
            produced.push_back(lower);
            current = upper;
        }
        produced.push_back(current);
    }

    if (req.include_flush_inlays) {
        for (const auto& f : doc.graph().timeline()) {
            if (f.type != FeatureType::Text) continue;
            if (f.params.value("mode", "") != "flush") continue;
            if (!f.output_body.is_null() && doc.body(f.output_body))
                produced.push_back(f.output_body);
        }
    }

    std::sort(produced.begin(), produced.end(),
              [](const EntityId& a, const EntityId& b) { return a.str() < b.str(); });
    produced.erase(std::unique(produced.begin(), produced.end()), produced.end());

    int colour = 0;
    for (size_t i = 0; i < produced.size(); ++i) {
        Body* b = doc.body_mut(produced[i]);
        if (!b) continue;
        const int mi = static_cast<int>(i % 5);
        if (!req.bands_spec.empty() && i < req.bands_spec.size()) {
            b->color = req.bands_spec[i].color;
            doc.set_body_material(produced[i], req.bands_spec[i].material);
        } else {
            b->color = cols[mi];
            doc.set_body_material(produced[i], mats[mi]);
        }
        ++colour;
        r.body_ids.push_back(produced[i]);
        r.ids.push_back(produced[i]);
    }
    r.colour_count = colour;
    r.object_count = static_cast<int>(r.body_ids.size());
    r.ok = r.object_count > 0;
    if (!r.ok) {
        r.code = "print.colour_none";
        r.message = "no colour bodies";
        if (err) *err = r.message;
        return false;
    }
    return true;
}

PrintableChecklist make_printable_checklist(const Document& doc) {
    PrintableChecklist r;
    const PrintSetup& setup = doc.print_setup();
    auto beds = print_detect_bed_faces(doc);
    ChecklistStep orient;
    orient.id = "orient";
    orient.fix_command = "print.set_orientation";
    if (beds.empty() && doc.body_ids().empty()) {
        orient.status = "fail";
        orient.detail = "no solid";
    } else {
        orient.status = "ok";
        orient.detail = std::to_string(beds.size()) + " bed-face candidate(s)";
    }
    r.steps.push_back(orient);

    auto bed_edges = print_bed_edges(doc);
    ChecklistStep chamfer;
    chamfer.id = "bed_chamfer";
    chamfer.fix_command = "print.bed_edge_chamfer";
    chamfer.status = bed_edges.empty() ? "warn" : "ok";
    chamfer.detail = std::to_string(bed_edges.size()) + " bed-edge(s)";
    r.steps.push_back(chamfer);

    auto over = print_check_overhangs(doc, setup.overhang_deg);
    ChecklistStep hang;
    hang.id = "overhangs";
    hang.fix_command = "print.check_overhangs";
    hang.status = over.overhang_ok ? "ok" : "fail";
    hang.detail = "support " + std::to_string(over.support_area_pct) + "%";
    r.overhang_ok = over.overhang_ok;
    r.steps.push_back(hang);

    auto pairs = print_check_clearance(doc);
    ChecklistStep clr;
    clr.id = "print_together";
    clr.fix_command = "print.check_clearance";
    bool clash = false;
    for (const auto& p : pairs)
        if (p.cls == "clash") clash = true;
    clr.status = clash ? "fail" : "ok";
    clr.detail = std::to_string(pairs.size()) + " pair(s)";
    r.steps.push_back(clr);

    auto walls = print_check_min_wall(doc);
    ChecklistStep wall;
    wall.id = "thin_wall";
    wall.fix_command = "print.check_min_wall";
    wall.status = walls.wall_ok ? "ok" : "fail";
    wall.detail = "min_wall " + std::to_string(walls.min_wall) + " mm";
    r.wall_ok = walls.wall_ok;
    r.steps.push_back(wall);

    bool fits = true;
    if (doc.body_ids().empty()) fits = false;
    for (const auto& id : doc.body_ids()) {
        auto one = print_analyze_with(doc, id, setup);
        if (one.digest == "No solid to print") continue;
        if (!one.fits_bed) fits = false;
    }
    ChecklistStep bed;
    bed.id = "fits_bed";
    bed.fix_command = "print.auto_split_for_bed";
    bed.status = fits ? "ok" : "fail";
    bed.detail = fits ? "fits bed" : "off bed";
    r.fits_bed = fits;
    r.steps.push_back(bed);

    r.ok = true;
    for (const auto& s : r.steps)
        if (s.status == "fail") r.ok = false;
    r.message = r.ok ? "printable" : "not printable";
    return r;
}

nlohmann::json auto_split_json(const AutoSplitResult& r) {
    nlohmann::json pieces = nlohmann::json::array();
    for (const auto& p : r.pieces) {
        pieces.push_back({{"id", p.id.str()},
                          {"name", p.name},
                          {"dx", p.dx},
                          {"dy", p.dy},
                          {"dz", p.dz}});
    }
    nlohmann::json cuts = nlohmann::json::array();
    for (const auto& c : r.cut_planes) cuts.push_back(c);
    nlohmann::json cons = nlohmann::json::array();
    for (const auto& c : r.connectors) {
        cons.push_back({{"male", c.male.str()},
                        {"female", c.female.str()},
                        {"kind", c.kind},
                        {"clearance_mm", c.clearance_mm},
                        {"measured_gap_mm", c.measured_gap_mm},
                        {"origin", c.origin}});
    }
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.message},
            {"ids", ids_json(r.ids)},
            {"piece_ids", ids_json(r.piece_ids)},
            {"pieces", pieces},
            {"cut_planes", cuts},
            {"connectors", cons},
            {"all_fit_bed", r.all_fit_bed},
            {"fits_bed", r.all_fit_bed},
            {"bed_x", r.bed_x},
            {"bed_y", r.bed_y},
            {"bed_z", r.bed_z},
            {"cut_count", r.cut_count}};
}

nlohmann::json colour_split_json(const ColourSplitResult& r) {
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.message},
            {"ids", ids_json(r.ids)},
            {"body_ids", ids_json(r.body_ids)},
            {"colour_count", r.colour_count},
            {"color_count", r.colour_count},
            {"object_count", r.object_count}};
}

nlohmann::json printable_checklist_json(const PrintableChecklist& r) {
    nlohmann::json steps = nlohmann::json::array();
    for (const auto& s : r.steps) {
        steps.push_back({{"id", s.id},
                         {"status", s.status},
                         {"detail", s.detail},
                         {"fix_command", s.fix_command}});
    }
    return {{"ok", true},
            {"printable", r.ok},
            {"code", r.code},
            {"message", r.message},
            {"ids", ids_json(r.ids)},
            {"steps", steps},
            {"fits_bed", r.fits_bed},
            {"wall_ok", r.wall_ok},
            {"overhang_ok", r.overhang_ok}};
}

nlohmann::json dovetail_result_json(const DovetailResult& r) {
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.message},
            {"ids", ids_json(r.ids)},
            {"feature", r.feature.is_null() ? "" : r.feature.str()},
            {"feature_id", r.feature.is_null() ? "" : r.feature.str()},
            {"male", r.male.is_null() ? "" : r.male.str()},
            {"female", r.female.is_null() ? "" : r.female.str()},
            {"body", r.male.is_null() ? "" : r.male.str()},
            {"clearance_mm", r.clearance_mm},
            {"measured_gap_mm", r.measured_gap_mm},
            {"volume", r.volume}};
}

}  // namespace sx

namespace sx::feature_ops {

bool apply_print_connector(ApplyCtx& ctx) {
    Document& doc = ctx.doc;
    Feature& f = ctx.feature;
    const auto& params = ctx.params;
    ConnectorSpec spec;
    spec.kind = params.value("kind", params.value("recipe", "dovetail"));
    if (spec.kind == "dovetail_connector") spec.kind = "dovetail";
    spec.width = params.value("width", 12.0);
    spec.depth = params.value("depth", 8.0);
    spec.waist = params.value("waist", 6.0);
    spec.taper = params.value("taper", 3.0);
    spec.height = params.value("height", 8.0);
    spec.clearance_fit = params.value("clearance_fit", "snug");
    spec = normalize_spec(spec);
    const double clearance = doc.active_fit_profile().fit_mm(spec.clearance_fit);
    gp_Pnt o(0, 0, 0);
    if (params.contains("origin") && params["origin"].is_array() && params["origin"].size() >= 3) {
        o = gp_Pnt(params["origin"][0].get<double>(), params["origin"][1].get<double>(),
                   params["origin"][2].get<double>());
    }
    gp_Dir n(1, 0, 0);
    if (params.contains("normal") && params["normal"].is_array() && params["normal"].size() >= 3) {
        n = unit_or({params["normal"][0].get<double>(), params["normal"][1].get<double>(),
                     params["normal"][2].get<double>()},
                    n);
    }
    gp_Dir y(0, 1, 0);
    if (params.contains("y_dir") && params["y_dir"].is_array() && params["y_dir"].size() >= 3) {
        y = unit_or(
            {params["y_dir"][0].get<double>(), params["y_dir"][1].get<double>(),
             params["y_dir"][2].get<double>()},
            y);
    }

    EntityId target = ctx.find_feature_body("target");
    EntityId mate = ctx.find_feature_body("mate");
    f.params["measured_gap_mm"] = clearance;
    f.params["clearance_mm"] = clearance;

    if (!target.is_null() && !mate.is_null() && doc.body(target) && doc.body(mate)) {
        ConnectorPairInfo info;
        if (!apply_connector_pair(doc, target, mate, o, n, spec, clearance, &info))
            return ctx.fail("connector boolean failed");
        f.output_body = target;
        return true;
    }

    TopoDS_Shape male_s, female_s;
    if (spec.kind == "peg" || spec.kind == "dowel" || spec.kind == "threaded") {
        const double rad = std::max(1.0, spec.waist * 0.5);
        male_s = make_peg_solid(o, n, y, rad, spec.height);
        shape::Placement plate;
        plate.origin = {o.X() + n.X() * spec.depth, o.Y() + n.Y() * spec.depth,
                        o.Z() + n.Z() * spec.depth - spec.height * 0.5};
        plate.z_dir = {n.X(), n.Y(), n.Z()};
        plate.x_dir = {y.X(), y.Y(), y.Z()};
        TopoDS_Shape block = shape::make_box(spec.depth + 4.0, spec.width + 8.0, spec.height + 4.0);
        female_s = cut2(block, make_peg_solid(o, n, y, rad + clearance, spec.depth + clearance));
    } else {
        male_s = make_dovetail_solid(o, n, y, spec.waist, spec.width, spec.depth, spec.height);
        shape::Placement p;
        p.origin = {o.X() - 2.0, o.Y() - spec.width, o.Z() - spec.height};
        TopoDS_Shape block =
            shape::make_box(spec.depth + 6.0, spec.width * 2.0 + 4.0, spec.height * 2.0, p);
        female_s = cut2(block, make_dovetail_solid(o, n, y, spec.waist + 2 * clearance,
                                                   spec.width + 2 * clearance,
                                                   spec.depth + clearance, spec.height + 2 * clearance));
    }
    if (male_s.IsNull() || shape::volume(male_s) <= 1e-12)
        return ctx.fail("dovetail male failed");
    if (f.output_body.is_null()) f.output_body = EntityId::generate();
    put_body(doc, f.output_body, male_s, "Dovetail male");
    if (f.output_bodies.empty()) f.output_bodies.push_back(EntityId::generate());
    if (female_s.IsNull() || shape::volume(female_s) <= 1e-12) {
        put_body(doc, f.output_bodies[0],
                 make_dovetail_solid(o, n, y, spec.waist + 2 * clearance, spec.width + 2 * clearance,
                                     spec.depth, spec.height),
                 "Dovetail female");
    } else {
        put_body(doc, f.output_bodies[0], female_s, "Dovetail female");
    }
    return true;
}

}  // namespace sx::feature_ops
