#include "sx/print.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <BRepBndLib.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <BRep_Tool.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <GeomLProp_SLProps.hxx>
#include <Geom_Surface.hxx>
#include <IntCurvesFace_ShapeIntersector.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include "sx/occt_types.hpp"
#include <gp_Dir.hxx>
#include <gp_Lin.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <vector>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#include <gp_Ax1.hxx>
#include <gp_Trsf.hxx>

#include <nlohmann/json.hpp>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/instances.hpp"
#include "sx/measure.hpp"
#include "sx/print_profile.hpp"
#include "sx/tessellate.hpp"

#include "sx/simcore_link.hpp"

namespace sx {
namespace {

std::array<double, 3> mul(const std::array<double, 9>& R, const std::array<double, 3>& p) {
    return {R[0] * p[0] + R[1] * p[1] + R[2] * p[2],
            R[3] * p[0] + R[4] * p[1] + R[5] * p[2],
            R[6] * p[0] + R[7] * p[1] + R[8] * p[2]};
}

gp_Dir face_normal(const TopoDS_Face& f) {
    BRepAdaptor_Surface adapt(f);
    if (adapt.GetType() == GeomAbs_Plane) {
        gp_Dir n = adapt.Plane().Axis().Direction();
        if (f.Orientation() == TopAbs_REVERSED) n.Reverse();
        return n;
    }
    double umin = 0, umax = 0, vmin = 0, vmax = 0;
    BRepTools::UVBounds(f, umin, umax, vmin, vmax);
    Handle(Geom_Surface) surf = BRep_Tool::Surface(f);
    GeomLProp_SLProps props(surf, 0.5 * (umin + umax), 0.5 * (vmin + vmax), 1, 1e-6);
    gp_Dir n(0, 0, 1);
    if (props.IsNormalDefined()) n = props.Normal();
    if (f.Orientation() == TopAbs_REVERSED) n.Reverse();
    return n;
}

gp_Pnt face_mid(const TopoDS_Face& f) {
    Handle(Geom_Surface) surf = BRep_Tool::Surface(f);
    double umin = 0, umax = 0, vmin = 0, vmax = 0;
    BRepTools::UVBounds(f, umin, umax, vmin, vmax);
    return surf->Value(0.5 * (umin + umax), 0.5 * (vmin + vmax));
}

double face_area(const TopoDS_Face& f) {
    GProp_GProps props;
    BRepGProp::SurfaceProperties(f, props);
    return props.Mass();
}

double ray_thickness(const TopoDS_Shape& solid, const gp_Pnt& mid, const gp_Dir& n) {
    gp_Pnt start = mid.Translated(gp_Vec(n) * -1e-3);
    gp_Lin lin(start, gp_Dir(-n.X(), -n.Y(), -n.Z()));
    IntCurvesFace_ShapeIntersector isect;
    isect.Load(solid, 1e-7);
    isect.Perform(lin, 1e-4, 1.0e6);
    double best = 1.0e9;
    for (int i = 1; i <= isect.NbPnt(); ++i) {
        const double w = isect.WParameter(i);
        if (w > 1e-4 && w < best) best = w;
    }
    // Ray starts 1e-3 inside the solid; add that inset back so a 1.2 mm
    // plate is not reported as 1.199 mm (which would fail min_wall 1.2).
    return best > 1.0e8 ? 0.0 : best + 1e-3;
}

std::array<double, 9> rot_from_axes(const std::array<double, 3>& x,
                                    const std::array<double, 3>& y,
                                    const std::array<double, 3>& z) {
    // Rows are the images of the standard basis in print space.
    return {x[0], y[0], z[0], x[1], y[1], z[1], x[2], y[2], z[2]};
}

std::vector<std::array<double, 9>> cube_rotations() {
    const std::array<double, 3> e[3] = {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}};
    std::vector<std::array<double, 9>> out;
    for (int z = 0; z < 3; ++z) {
        for (int zs : {1, -1}) {
            std::array<double, 3> Z{e[z][0] * zs, e[z][1] * zs, e[z][2] * zs};
            const int x0 = (z + 1) % 3;
            for (int twist = 0; twist < 4; ++twist) {
                std::array<double, 3> X = e[x0];
                std::array<double, 3> Y = {(Z[1] * X[2] - Z[2] * X[1]),
                                           (Z[2] * X[0] - Z[0] * X[2]),
                                           (Z[0] * X[1] - Z[1] * X[0])};
                if (twist % 2 == 1) {
                    const auto t = X;
                    X = {-Y[0], -Y[1], -Y[2]};
                    Y = t;
                    if (twist == 3) {
                        X = {-X[0], -X[1], -X[2]};
                        Y = {-Y[0], -Y[1], -Y[2]};
                    }
                } else if (twist == 2) {
                    X = {-X[0], -X[1], -X[2]};
                    Y = {-Y[0], -Y[1], -Y[2]};
                }
                // Re-orthogonalize Y = Z × X
                Y = {Z[1] * X[2] - Z[2] * X[1], Z[2] * X[0] - Z[0] * X[2],
                     Z[0] * X[1] - Z[1] * X[0]};
                out.push_back(rot_from_axes(X, Y, Z));
            }
        }
    }
    return out;
}

PrintReport analyze_with(const Document& doc, const EntityId& body, const PrintSetup& setup) {
    PrintReport r;
    const Body* b = doc.body(body);
    if (!b || b->shape.IsNull()) {
        r.digest = "No solid to print";
        r.wall_ok = false;
        r.fits_bed = false;
        return r;
    }

    Bnd_Box box;
    BRepBndLib::AddOptimal(b->shape, box, false);
    double xmin, ymin, zmin, xmax, ymax, zmax;
    box.Get(xmin, ymin, zmin, xmax, ymax, zmax);
    const std::array<double, 3> corners[8] = {
        {xmin, ymin, zmin}, {xmax, ymin, zmin}, {xmin, ymax, zmin}, {xmax, ymax, zmin},
        {xmin, ymin, zmax}, {xmax, ymin, zmax}, {xmin, ymax, zmax}, {xmax, ymax, zmax},
    };
    double px0 = 1e9, py0 = 1e9, pz0 = 1e9, px1 = -1e9, py1 = -1e9, pz1 = -1e9;
    for (const auto& c : corners) {
        const auto p = mul(setup.rot, c);
        px0 = std::min(px0, p[0]);
        py0 = std::min(py0, p[1]);
        pz0 = std::min(pz0, p[2]);
        px1 = std::max(px1, p[0]);
        py1 = std::max(py1, p[1]);
        pz1 = std::max(pz1, p[2]);
    }
    r.height = pz1 - pz0;
    r.bbox_x = px1 - px0;
    r.bbox_y = py1 - py0;
    r.fits_bed = r.bbox_x <= setup.bed_x + 1e-6 && r.bbox_y <= setup.bed_y + 1e-6 &&
                 r.height <= setup.bed_z + 1e-6;

    const double sin_th = std::sin(setup.overhang_deg * 3.14159265358979323846 / 180.0);
    double min_t = 1e9;
    double over_a = 0.0;
    double total_a = 0.0;
    double bed_a = 0.0;
    // Map faces to a stable OCCT order that matches Body::subshape_ids.
    sx::occt::ShapeIndexedMap faces;
    TopExp::MapShapes(b->shape, TopAbs_FACE, faces);
    const auto& face_ids = b->subshape_ids.at(EntityKind::Face);
    r.thin_faces.clear();
    r.overhang_face_areas.clear();
    r.wall_violations.clear();
    r.bed_faces.clear();
    const double cx = 0.5 * (px0 + px1);
    const double cy = 0.5 * (py0 + py1);
    const double half_diag = 0.5 * std::hypot(r.bbox_x, r.bbox_y) + 1e-9;
    for (int fi = 1; fi <= faces.Extent(); ++fi) {
        const TopoDS_Face f = TopoDS::Face(faces(fi));
        const gp_Pnt mid = face_mid(f);
        const gp_Dir n = face_normal(f);
        const double t = ray_thickness(b->shape, mid, n);
        BRepAdaptor_Surface wall_surf(f);
        const bool threadish = wall_surf.GetType() == GeomAbs_Cone ||
                               wall_surf.GetType() == GeomAbs_SurfaceOfRevolution ||
                               wall_surf.GetType() == GeomAbs_BSplineSurface;
        if (t > 1e-6 && t < min_t && !(setup.thread_flank_exemption && threadish)) min_t = t;
        const EntityId fid = face_ids[static_cast<size_t>(fi - 1)];
        if (t > 1e-6 && t + 1e-6 < setup.min_wall &&
            !(setup.thread_flank_exemption && threadish)) {
            r.thin_faces.push_back(fid);
            WallViolation v;
            v.body = body;
            v.face = fid;
            v.thickness_mm = t;
            v.position = {mid.X(), mid.Y(), mid.Z()};
            r.wall_violations.push_back(v);
        }

        const auto n_p = mul(setup.rot, {n.X(), n.Y(), n.Z()});
        const auto m_p = mul(setup.rot, {mid.X(), mid.Y(), mid.Z()});
        const double a = face_area(f);
        total_a += a;
        const bool on_bed = std::abs(m_p[2] - pz0) < 1e-3;
        if (on_bed) bed_a += a;
        if (!on_bed && n_p[2] < -sin_th) {
            over_a += a;
            r.overhang_face_areas.emplace_back(fid, a);
            OverhangFace hit;
            hit.body = body;
            hit.face = fid;
            hit.area_mm2 = a;
            const double nz = std::max(-1.0, std::min(1.0, -n_p[2]));
            hit.slope_deg = std::asin(nz) * 180.0 / 3.14159265358979323846;
            const double from_vert = 90.0 - hit.slope_deg;
            if (setup.thread_flank_exemption &&
                ((from_vert > 10.0 && from_vert < 20.0) ||
                 (from_vert > 25.0 && from_vert < 35.0))) {
                hit.exemption = "thread flank";
            }
            r.overhang_faces.push_back(hit);
        }
        BRepAdaptor_Surface adapt(f);
        if (adapt.GetType() == GeomAbs_Plane && n_p[2] < -0.95) {
            BedFaceCandidate bf;
            bf.body = body;
            bf.face = fid;
            bf.area_mm2 = a;
            bf.normal = {n.X(), n.Y(), n.Z()};
            bf.centroid = {mid.X(), mid.Y(), mid.Z()};
            const double off = std::hypot(m_p[0] - cx, m_p[1] - cy);
            bf.stability = a * (1.0 - std::min(1.0, off / half_diag));
            r.bed_faces.push_back(bf);
        }
    }
    std::sort(r.bed_faces.begin(), r.bed_faces.end(),
              [](const BedFaceCandidate& a, const BedFaceCandidate& b) {
                  if (a.area_mm2 != b.area_mm2) return a.area_mm2 > b.area_mm2;
                  return a.stability > b.stability;
              });
    const double aabb_min = std::min(r.bbox_x, std::min(r.bbox_y, r.height));
    // Face midpoints can sit in a hole; ray thickness then reports a long
    // chord across the remaining rim. Cap by the AABB thin axis so a 5 mm
    // plate never digests as "min wall 16 mm".
    if (min_t > 1e8)
        min_t = aabb_min;
    else
        min_t = std::min(min_t, aabb_min);
    r.min_wall = min_t;
    r.overhang_area = over_a;
    r.overhang_face_count = static_cast<int>(r.overhang_face_areas.size());
    r.total_face_area = total_a;
    const double denom = std::max(1e-9, total_a - bed_a);
    r.support_area_pct = 100.0 * over_a / denom;
    r.wall_ok = r.min_wall + 1e-6 >= setup.min_wall;
    r.overhang_ok = over_a < 1e-3;

    char digest[256];
    std::snprintf(digest, sizeof(digest),
                  "min wall %.2f mm%s · overhang %.2f mm² · support %.2f%%%s · nozzle %.2f mm",
                  r.min_wall, r.wall_ok ? "" : " (thin)", r.overhang_area, r.support_area_pct,
                  r.fits_bed ? " · fits bed" : " · off bed", setup.nozzle_mm);
    r.digest = digest;
    return r;
}

}  // namespace

PrintReport print_analyze(const Document& doc, const EntityId& body) {
    return analyze_with(doc, body, doc.print_setup());
}

PrintReport print_analyze_with(const Document& doc, const EntityId& body, const PrintSetup& setup) {
    return analyze_with(doc, body, setup);
}

PrintReport print_orient(Document& doc, const EntityId& body) {
    PrintSetup best = doc.print_setup();
    PrintReport best_r = analyze_with(doc, body, best);
    for (const auto& R : cube_rotations()) {
        PrintSetup cand = best;
        cand.rot = R;
        const PrintReport rr = analyze_with(doc, body, cand);
        const bool better = (rr.overhang_area + 1e-4 < best_r.overhang_area) ||
                            (std::abs(rr.overhang_area - best_r.overhang_area) < 1e-4 &&
                             rr.height + 1e-4 < best_r.height);
        if (better) {
            best = cand;
            best_r = rr;
        }
    }
    doc.set_print_setup(best);
    return best_r;
}

gp_Trsf print_rotation_trsf(const PrintSetup& s) {
    gp_Trsf t;
    t.SetValues(s.rot[0], s.rot[1], s.rot[2], 0, s.rot[3], s.rot[4], s.rot[5], 0, s.rot[6],
                s.rot[7], s.rot[8], 0);
    return t;
}

namespace {

PrintReport merge_body_reports(const Document& doc, const PrintSetup& setup) {
    PrintReport acc;
    acc.wall_ok = true;
    acc.overhang_ok = true;
    acc.fits_bed = true;
    acc.min_wall = 1e9;
    acc.exemptions = {{"thread_flank", "thread flank", setup.thread_flank_exemption}};
    bool any = false;
    for (const auto& id : doc.body_ids()) {
        PrintReport one = analyze_with(doc, id, setup);
        if (one.digest == "No solid to print") continue;
        any = true;
        acc.min_wall = std::min(acc.min_wall, one.min_wall);
        acc.overhang_area += one.overhang_area;
        acc.overhang_face_count += one.overhang_face_count;
        acc.total_face_area += one.total_face_area;
        acc.height = std::max(acc.height, one.height);
        acc.bbox_x = std::max(acc.bbox_x, one.bbox_x);
        acc.bbox_y = std::max(acc.bbox_y, one.bbox_y);
        acc.fits_bed = acc.fits_bed && one.fits_bed;
        acc.wall_ok = acc.wall_ok && one.wall_ok;
        acc.overhang_ok = acc.overhang_ok && one.overhang_ok;
        acc.thin_faces.insert(acc.thin_faces.end(), one.thin_faces.begin(), one.thin_faces.end());
        acc.overhang_face_areas.insert(acc.overhang_face_areas.end(), one.overhang_face_areas.begin(),
                                       one.overhang_face_areas.end());
        acc.overhang_faces.insert(acc.overhang_faces.end(), one.overhang_faces.begin(),
                                  one.overhang_faces.end());
        acc.wall_violations.insert(acc.wall_violations.end(), one.wall_violations.begin(),
                                   one.wall_violations.end());
        acc.bed_faces.insert(acc.bed_faces.end(), one.bed_faces.begin(), one.bed_faces.end());
    }
    if (!any) {
        acc.min_wall = 0;
        acc.digest = "No solid to print";
        acc.wall_ok = false;
        acc.fits_bed = false;
        return acc;
    }
    std::sort(acc.bed_faces.begin(), acc.bed_faces.end(),
              [](const BedFaceCandidate& a, const BedFaceCandidate& b) {
                  if (a.area_mm2 != b.area_mm2) return a.area_mm2 > b.area_mm2;
                  return a.stability > b.stability;
              });
    acc.support_area_pct =
        acc.total_face_area > 1e-9 ? 100.0 * acc.overhang_area / acc.total_face_area : 0.0;
    char digest[256];
    std::snprintf(digest, sizeof(digest),
                  "min wall %.2f mm%s · overhang %.2f mm² · support %.2f%%%s · nozzle %.2f mm",
                  acc.min_wall, acc.wall_ok ? "" : " (thin)", acc.overhang_area, acc.support_area_pct,
                  acc.fits_bed ? " · fits bed" : " · off bed", setup.nozzle_mm);
    acc.digest = digest;
    return acc;
}

std::string classify_print_gap(double dist, bool clash, double too_tight_mm) {
    if (clash || dist < 0.0) return "clash";
    if (dist + 1e-9 < too_tight_mm) return "too_tight";
    return "ok";
}

EntityId face_nearest_point(const Document& doc, const EntityId& body, const gp_Pnt& p) {
    const Body* b = doc.body(body);
    if (!b) {
        const Instance* inst = doc.instance(body);
        if (inst) b = doc.body(inst->source_body);
    }
    if (!b) return {};
    auto it = b->subshape_ids.find(EntityKind::Face);
    if (it == b->subshape_ids.end()) return {};
    EntityId best;
    double best_d = 1e300;
    for (const auto& fid : it->second) {
        TopoDS_Shape sh = doc.resolve(fid);
        if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
        const gp_Pnt m = face_mid(TopoDS::Face(sh));
        const double d = m.Distance(p);
        if (d < best_d) {
            best_d = d;
            best = fid;
        }
    }
    return best;
}

void fill_pair_detail(const Document& doc, PrintClearancePair* p) {
    if (!p) return;
    const gp_Pnt pa(p->point_a[0], p->point_a[1], p->point_a[2]);
    const gp_Pnt pb(p->point_b[0], p->point_b[1], p->point_b[2]);
    p->face_a = face_nearest_point(doc, p->a, pa);
    p->face_b = face_nearest_point(doc, p->b, pb);
}

}  // namespace

PrintReport print_check_overhangs(const Document& doc, double overhang_deg) {
    PrintSetup s = doc.print_setup();
    if (overhang_deg > 0.0) s.overhang_deg = overhang_deg;
    return merge_body_reports(doc, s);
}

PrintReport print_check_min_wall(const Document& doc, double min_wall_mm) {
    PrintSetup s = doc.print_setup();
    if (min_wall_mm > 0.0) s.min_wall = min_wall_mm;
    else s.min_wall = doc.active_fit_profile().min_wall_mm;
    return merge_body_reports(doc, s);
}

std::vector<BedFaceCandidate> print_detect_bed_faces(const Document& doc) {
    return merge_body_reports(doc, doc.print_setup()).bed_faces;
}

std::vector<PrintClearancePair> print_check_clearance(const Document& doc) {
    std::vector<PrintClearancePair> out;
    const double too_tight = 2.0 * doc.active_fit_profile().snug_mm;
    if (doc.instances().size() >= 2) {
        auto report = instance_interference(doc, 0.0, too_tight);
        for (const auto& c : report.pairs) {
            std::string cls = "ok";
            if (c.cls == PairClass::Clash) cls = "clash";
            else if (c.distance_mm + 1e-9 < too_tight) cls = "too_tight";
            PrintClearancePair p;
            p.a = c.a;
            p.b = c.b;
            p.distance_mm = c.distance_mm;
            p.cls = cls;
            p.point_a = c.point_a;
            p.point_b = c.point_b;
            fill_pair_detail(doc, &p);
            out.push_back(p);
        }
        return out;
    }
    const auto ids = doc.body_ids();
    if (ids.size() < 2) return out;
    std::vector<EntityId> sorted = ids;
    std::sort(sorted.begin(), sorted.end(),
              [](const EntityId& a, const EntityId& b) { return a.str() < b.str(); });
    for (size_t i = 0; i < sorted.size(); ++i) {
        for (size_t j = i + 1; j < sorted.size(); ++j) {
            auto md = measure::min_distance(doc, sorted[i], sorted[j]);
            if (!md) continue;
            const bool clash = md->distance < 1e-6;
            PrintClearancePair p;
            p.a = sorted[i];
            p.b = sorted[j];
            p.distance_mm = md->distance;
            p.cls = classify_print_gap(md->distance, clash, too_tight);
            p.point_a = md->point_a;
            p.point_b = md->point_b;
            fill_pair_detail(doc, &p);
            out.push_back(p);
        }
    }
    return out;
}

std::vector<EntityId> print_bed_edges(const Document& doc) {
    std::vector<EntityId> out;
    auto beds = print_detect_bed_faces(doc);
    std::sort(beds.begin(), beds.end(), [](const BedFaceCandidate& a, const BedFaceCandidate& b) {
        return a.face.str() < b.face.str();
    });
    std::vector<EntityId> bed_faces;
    for (const auto& b : beds) bed_faces.push_back(b.face);

    auto is_bed = [&](const EntityId& f) {
        return std::find(bed_faces.begin(), bed_faces.end(), f) != bed_faces.end();
    };

    for (const auto& bf : beds) {
        const Body* body = doc.body(bf.body);
        if (!body) continue;
        TopoDS_Shape fs = doc.resolve(bf.face);
        if (fs.IsNull() || fs.ShapeType() != TopAbs_FACE) continue;
        const TopoDS_Face face = TopoDS::Face(fs);
        auto eit = body->subshape_ids.find(EntityKind::Edge);
        if (eit == body->subshape_ids.end()) continue;
        sx::occt::ShapeIndexedMap emap;
        TopExp::MapShapes(body->shape, TopAbs_EDGE, emap);
        for (size_t i = 0; i < eit->second.size(); ++i) {
            const int idx = static_cast<int>(i) + 1;
            if (idx > emap.Extent()) continue;
            const TopoDS_Shape es = emap(idx);
            bool on_face = false;
            for (TopExp_Explorer ex(face, TopAbs_EDGE); ex.More(); ex.Next()) {
                if (es.IsSame(ex.Current())) {
                    on_face = true;
                    break;
                }
            }
            if (!on_face) continue;
            // Skip edges shared by two bed faces (internal).
            int bed_adj = 0;
            auto fit = body->subshape_ids.find(EntityKind::Face);
            if (fit != body->subshape_ids.end()) {
                sx::occt::ShapeIndexedMap fmap;
                TopExp::MapShapes(body->shape, TopAbs_FACE, fmap);
                for (size_t fi = 0; fi < fit->second.size(); ++fi) {
                    const int fidx = static_cast<int>(fi) + 1;
                    if (fidx > fmap.Extent()) continue;
                    bool shares = false;
                    for (TopExp_Explorer ex(fmap(fidx), TopAbs_EDGE); ex.More(); ex.Next()) {
                        if (es.IsSame(ex.Current())) {
                            shares = true;
                            break;
                        }
                    }
                    if (shares && is_bed(fit->second[fi])) ++bed_adj;
                }
            }
            if (bed_adj >= 2) continue;
            out.push_back(eit->second[i]);
        }
    }
    std::sort(out.begin(), out.end(),
              [](const EntityId& a, const EntityId& b) { return a.str() < b.str(); });
    out.erase(std::unique(out.begin(), out.end()), out.end());
    return out;
}

bool print_set_orientation_rot(Document& doc, const std::array<double, 9>& rot) {
    PrintSetup s = doc.print_setup();
    s.rot = rot;
    doc.set_print_setup(s);
    return true;
}

bool print_set_orientation_face(Document& doc, const EntityId& face) {
    TopoDS_Shape sh = doc.resolve(face);
    if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) return false;
    const TopoDS_Face f = TopoDS::Face(sh);
    const gp_Dir n = face_normal(f);
    gp_Dir from = n;
    gp_Dir to(0, 0, -1);
    gp_Trsf t;
    if (from.IsParallel(to, 1e-9)) {
        if (from.Dot(to) < 0.0) {
            t.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(1, 0, 0)), M_PI);
        }
    } else {
        gp_Vec axis = gp_Vec(from).Crossed(gp_Vec(to));
        const double ang = from.Angle(to);
        t.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(axis)), ang);
    }
    std::array<double, 9> rot{};
    rot[0] = t.Value(1, 1);
    rot[1] = t.Value(1, 2);
    rot[2] = t.Value(1, 3);
    rot[3] = t.Value(2, 1);
    rot[4] = t.Value(2, 2);
    rot[5] = t.Value(2, 3);
    rot[6] = t.Value(3, 1);
    rot[7] = t.Value(3, 2);
    rot[8] = t.Value(3, 3);
    return print_set_orientation_rot(doc, rot);
}

nlohmann::json print_report_json(const PrintReport& r) {
    nlohmann::json thin = nlohmann::json::array();
    for (const auto& id : r.thin_faces) thin.push_back(id.str());
    nlohmann::json over = nlohmann::json::array();
    for (const auto& p : r.overhang_face_areas)
        over.push_back({{"id", p.first.str()}, {"area_mm2", p.second}});
    nlohmann::json over_ex = nlohmann::json::array();
    for (const auto& h : r.overhang_faces) {
        over_ex.push_back({{"body", h.body.str()},
                           {"face", h.face.str()},
                           {"area_mm2", h.area_mm2},
                           {"slope_deg", h.slope_deg},
                           {"exemption", h.exemption}});
    }
    nlohmann::json ex = nlohmann::json::array();
    for (const auto& e : r.exemptions)
        ex.push_back({{"id", e.id}, {"label", e.label}, {"enabled", e.enabled}});
    nlohmann::json walls = nlohmann::json::array();
    for (const auto& v : r.wall_violations) {
        walls.push_back({{"body", v.body.str()},
                         {"face", v.face.str()},
                         {"thickness_mm", v.thickness_mm},
                         {"position", v.position}});
    }
    nlohmann::json beds = nlohmann::json::array();
    for (const auto& b : r.bed_faces) {
        beds.push_back({{"body", b.body.str()},
                        {"face", b.face.str()},
                        {"area_mm2", b.area_mm2},
                        {"stability", b.stability},
                        {"normal", b.normal},
                        {"centroid", b.centroid}});
    }
    nlohmann::json clr = nlohmann::json::array();
    for (const auto& c : r.clearance) {
        clr.push_back({{"a", c.a.str()},
                       {"b", c.b.str()},
                       {"class", c.cls},
                       {"distance_mm", c.distance_mm},
                       {"point_a", c.point_a},
                       {"point_b", c.point_b},
                       {"face_a", c.face_a.is_null() ? "" : c.face_a.str()},
                       {"face_b", c.face_b.is_null() ? "" : c.face_b.str()}});
    }
    return {{"min_wall", r.min_wall},
            {"overhang_area", r.overhang_area},
            {"support_area_pct", r.support_area_pct},
            {"overhang_face_count", r.overhang_face_count},
            {"height", r.height},
            {"bbox_x", r.bbox_x},
            {"bbox_y", r.bbox_y},
            {"fits_bed", r.fits_bed},
            {"wall_ok", r.wall_ok},
            {"overhang_ok", r.overhang_ok},
            {"digest", r.digest},
            {"thin_faces", thin},
            {"overhang_faces", over},
            {"overhang_hits", over_ex},
            {"exemptions", ex},
            {"wall_violations", walls},
            {"bed_faces", beds},
            {"clearance", clr}};
}

void to_json(nlohmann::json& j, const PrintSetup& s) {
    j = nlohmann::json{{"bed_x", s.bed_x},
                       {"bed_y", s.bed_y},
                       {"bed_z", s.bed_z},
                       {"layer_height", s.layer_height},
                       {"min_wall", s.min_wall},
                       {"overhang_deg", s.overhang_deg},
                       {"nozzle_mm", s.nozzle_mm},
                       {"material", s.material},
                       {"rot", s.rot},
                       {"mesh_linear", s.mesh_linear},
                       {"mesh_angular", s.mesh_angular},
                       {"thread_flank_exemption", s.thread_flank_exemption}};
}

void from_json(const nlohmann::json& j, PrintSetup& s) {
    if (j.contains("bed_x")) s.bed_x = j["bed_x"].get<double>();
    if (j.contains("bed_y")) s.bed_y = j["bed_y"].get<double>();
    if (j.contains("bed_z")) s.bed_z = j["bed_z"].get<double>();
    if (j.contains("layer_height")) s.layer_height = j["layer_height"].get<double>();
    if (j.contains("min_wall")) s.min_wall = j["min_wall"].get<double>();
    if (j.contains("overhang_deg")) s.overhang_deg = j["overhang_deg"].get<double>();
    if (j.contains("nozzle_mm")) s.nozzle_mm = j["nozzle_mm"].get<double>();
    if (j.contains("material") && j["material"].is_string())
        s.material = j["material"].get<std::string>();
    if (j.contains("rot") && j["rot"].is_array() && j["rot"].size() == 9)
        s.rot = j["rot"].get<std::array<double, 9>>();
    if (j.contains("mesh_linear")) s.mesh_linear = j["mesh_linear"].get<double>();
    if (j.contains("mesh_angular")) s.mesh_angular = j["mesh_angular"].get<double>();
    if (j.contains("thread_flank_exemption"))
        s.thread_flank_exemption = j["thread_flank_exemption"].get<bool>();
}

}  // namespace sx
