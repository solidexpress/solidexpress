#include "sx/sketch.hpp"
#include "sx/sketch_regions.hpp"
#include "sketch_region_detail.hpp"
#include "sx/shape_utils.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepAlgoAPI_Splitter.hxx>
#include <BRepBndLib.hxx>
#include <BRepTools_WireExplorer.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepClass_FaceClassifier.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <TopAbs_State.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Wire.hxx>
#include <BRep_Builder.hxx>
#include <GCPnts_QuasiUniformDeflection.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <GeomAbs_CurveType.hxx>
#include <Geom_Circle.hxx>
#include <Geom_TrimmedCurve.hxx>
#include <Geom_Ellipse.hxx>
#include <ShapeExtend_WireData.hxx>
#include <ShapeFix_Wire.hxx>
#include "sx/bounded_fuzzy.hpp"
#include "sx/occt_types.hpp"
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <gp_Dir.hxx>
#include <gp_Elips.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <set>
#include <string>
#include <tuple>
#include <vector>

namespace sx {

namespace region_detail {

constexpr double kPi = 3.14159265358979323846;
constexpr double kTwoPi = 2.0 * kPi;
constexpr double kArcAngleTol = 1e-2;

double wrap_signed_angle(double d) {
    d = std::fmod(d, kTwoPi);
    if (d > kPi) d -= kTwoPi;
    if (d <= -kPi) d += kTwoPi;
    return d;
}

double ccw_sweep(double from, double to) {
    double s = to - from;
    while (s <= 0.0) s += kTwoPi;
    while (s > kTwoPi) s -= kTwoPi;
    return s;
}

bool arc_angles_from_endpoints(double cx, double cy, double sa, double ea,
                               double sx, double sy, double ex, double ey,
                               double& sa_out, double& ea_out) {
    const double sa_pt = std::atan2(sy - cy, sx - cx);
    const double ea_pt = std::atan2(ey - cy, ex - cx);
    if (std::abs(wrap_signed_angle(sa - sa_pt)) <= kArcAngleTol &&
        std::abs(wrap_signed_angle(ea - ea_pt)) <= kArcAngleTol)
        return false;
    double sweep = ccw_sweep(sa_pt, ea_pt);
    if (sweep < 1e-9) sweep = kTwoPi;
    sa_out = sa_pt;
    ea_out = sa_pt + sweep;
    return true;
}


gp_Pnt face_com(const TopoDS_Shape& face) {
    GProp_GProps props;
    BRepGProp::SurfaceProperties(face, props);
    return props.CentreOfMass();
}

long long q6(double v) { return std::llround(v * 1e6); }

std::string edge_sort_key(const TopoDS_Edge& e) {
    BRepAdaptor_Curve c(e);
    gp_Pnt a = c.Value(c.FirstParameter());
    gp_Pnt b = c.Value(c.LastParameter());
    auto ta = std::make_tuple(q6(a.X()), q6(a.Y()), q6(a.Z()));
    auto tb = std::make_tuple(q6(b.X()), q6(b.Y()), q6(b.Z()));
    if (tb < ta) std::swap(a, b);
    char buf[192];
    std::snprintf(buf, sizeof buf, "%lld %lld %lld %lld %lld %lld", q6(a.X()), q6(a.Y()),
                  q6(a.Z()), q6(b.X()), q6(b.Y()), q6(b.Z()));
    return buf;
}

// Stable face id from the boundary: sorted quantized edge endpoints (the
// identity of the sketch entities that bound the face, without depending on
// TopExp order or OCCT handle addresses).
std::string face_boundary_id(const TopoDS_Shape& face) {
    std::vector<std::string> keys;
    for (TopExp_Explorer ex(face, TopAbs_EDGE); ex.More(); ex.Next())
        keys.push_back(edge_sort_key(TopoDS::Edge(ex.Current())));
    std::sort(keys.begin(), keys.end());
    std::string id;
    for (const auto& k : keys) {
        if (!id.empty()) id += '|';
        id += k;
    }
    return id;
}

bool face_sort_less(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    const long long qa = q6(std::abs(shape::area(a)));
    const long long qb = q6(std::abs(shape::area(b)));
    if (qa != qb) return qa > qb;
    const gp_Pnt ca = face_com(a), cb = face_com(b);
    const long long ax = q6(ca.X()), bx = q6(cb.X());
    if (ax != bx) return ax < bx;
    const long long ay = q6(ca.Y()), by = q6(cb.Y());
    if (ay != by) return ay < by;
    const long long az = q6(ca.Z()), bz = q6(cb.Z());
    if (az != bz) return az < bz;
    return face_boundary_id(a) < face_boundary_id(b);
}

void sort_faces_by_area(std::vector<TopoDS_Shape>& faces) {
    std::stable_sort(faces.begin(), faces.end(), face_sort_less);
}

void sort_edges_stable(std::vector<TopoDS_Edge>& edges) {
    std::stable_sort(edges.begin(), edges.end(), [](const TopoDS_Edge& a, const TopoDS_Edge& b) {
        return edge_sort_key(a) < edge_sort_key(b);
    });
}

bool point_inside_face(const TopoDS_Face& face, const gp_Pnt& p) {
    BRepClass_FaceClassifier cls(face, p, 1e-6);
    return cls.State() == TopAbs_IN || cls.State() == TopAbs_ON;
}

TopoDS_Face wire_face(const gp_Pln& pln, const TopoDS_Wire& wire) {
    BRepBuilderAPI_MakeFace mk(pln, wire);
    if (mk.IsDone()) return mk.Face();
    BRepBuilderAPI_MakeFace rev(pln, TopoDS::Wire(wire.Reversed()));
    if (rev.IsDone()) return rev.Face();
    return {};
}

TopoDS_Shape largest_face_below(const TopoDS_Shape& shape, double below) {
    std::vector<TopoDS_Shape> faces;
    for (TopExp_Explorer ex(shape, TopAbs_FACE); ex.More(); ex.Next()) faces.push_back(ex.Current());
    sort_faces_by_area(faces);
    TopoDS_Shape best;
    double best_a = -1.0;
    for (const auto& f : faces) {
        const double a = std::abs(shape::area(f));
        if (a < below - 1e-6 && a > best_a) {
            best_a = a;
            best = f;
        }
    }
    return best;
}

bool fuse_with_bounded_fuzzy(TopoDS_Shape& a, const TopoDS_Shape& b) {
    for (double f : fuzzy_ladder(a, b)) {
        BRepAlgoAPI_Fuse fuse(a, b);
        if (f > 0.0) fuse.SetFuzzyValue(f);
        fuse.Build();
        if (fuse.IsDone() && !fuse.Shape().IsNull()) {
            a = fuse.Shape();
            return true;
        }
    }
    return false;
}

int count_split_interior(const TopoDS_Shape& split, const Bnd_Box& pad_box, double span) {
    if (split.IsNull() || pad_box.IsVoid()) return 0;
    double px0, py0, pz0, px1, py1, pz1;
    pad_box.Get(px0, py0, pz0, px1, py1, pz1);
    const double tolb = std::max(1e-4, span * 1e-4);
    int n = 0;
    for (TopExp_Explorer ex(split, TopAbs_FACE); ex.More(); ex.Next()) {
        TopoDS_Face f = TopoDS::Face(ex.Current());
        Bnd_Box fb;
        BRepBndLib::Add(f, fb);
        if (fb.IsVoid()) continue;
        double fx0, fy0, fz0, fx1, fy1, fz1;
        fb.Get(fx0, fy0, fz0, fx1, fy1, fz1);
        int hits = 0;
        if (std::abs(fx0 - px0) < tolb) ++hits;
        if (std::abs(fy0 - py0) < tolb) ++hits;
        if (std::abs(fz0 - pz0) < tolb) ++hits;
        if (std::abs(fx1 - px1) < tolb) ++hits;
        if (std::abs(fy1 - py1) < tolb) ++hits;
        if (std::abs(fz1 - pz1) < tolb) ++hits;
        if (hits >= 4) continue;
        if (shape::area(f) < 1e-8) continue;
        ++n;
    }
    return n;
}

TopoDS_Shape split_with_bounded_fuzzy(const sx::occt::ShapeList& args,
                                      const sx::occt::ShapeList& tools, double diag,
                                      const Bnd_Box& pad_box, double span) {
    TopoDS_Shape best;
    int best_n = -1;
    double best_f = 1e300;
    for (double f : fuzzy_ladder(diag)) {
        BRepAlgoAPI_Splitter retry;
        retry.SetArguments(args);
        retry.SetTools(tools);
        if (f > 0.0) retry.SetFuzzyValue(f);
        retry.Build();
        if (!retry.IsDone()) continue;
        const int n = count_split_interior(retry.Shape(), pad_box, span);
        if (n > best_n || (n == best_n && f < best_f)) {
            best = retry.Shape();
            best_n = n;
            best_f = f;
        }
    }
    return best_n > 0 ? best : TopoDS_Shape{};
}

TopoDS_Shape cut_with_bounded_fuzzy(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    for (double f : fuzzy_ladder(a, b)) {
        BRepAlgoAPI_Cut cut(a, b);
        if (f > 0.0) cut.SetFuzzyValue(f);
        cut.Build();
        if (cut.IsDone() && !cut.Shape().IsNull()) return cut.Shape();
    }
    return {};
}

// Nested interior wires that overlap (two AF hexes, leftover 12-point
// triangles) do not punch through MakeFace. Fuse the hole faces first so
// a sequential cut cannot nibble the ring wall, then cut once.
TopoDS_Shape cut_holes_from_outer(const gp_Pln& pln, const TopoDS_Wire& outer,
                                  const std::vector<TopoDS_Wire>& holes) {
    TopoDS_Face outer_face = wire_face(pln, outer);
    if (outer_face.IsNull()) return {};
    const double outer_area = std::abs(shape::area(outer_face));
    TopoDS_Shape cutter;
    for (const auto& h : holes) {
        TopoDS_Face hf = wire_face(pln, h);
        if (hf.IsNull()) continue;
        if (cutter.IsNull()) {
            cutter = hf;
            continue;
        }
        if (!fuse_with_bounded_fuzzy(cutter, hf)) continue;
    }
    if (cutter.IsNull()) return {};
    TopoDS_Shape ring_cut = cut_with_bounded_fuzzy(outer_face, cutter);
    if (ring_cut.IsNull()) return {};
    TopoDS_Shape ring = largest_face_below(ring_cut, outer_area);
    if (ring.IsNull() || std::abs(shape::area(ring)) >= outer_area - 1e-4) return {};
    return ring;
}

TopoDS_Shape face_with_holes(const gp_Pln& pln, const TopoDS_Wire& outer,
                             const std::vector<TopoDS_Wire>& holes) {
    auto try_build = [&](bool reverse_holes) -> TopoDS_Shape {
        BRepBuilderAPI_MakeFace mk(pln, outer);
        for (const auto& h : holes) {
            TopoDS_Wire hw = h;
            if (reverse_holes) hw = TopoDS::Wire(h.Reversed());
            mk.Add(hw);
        }
        if (!mk.IsDone()) return {};
        return mk.Face();
    };
    TopoDS_Shape face = try_build(true);
    if (face.IsNull()) face = try_build(false);
    double outer_area = 0.0;
    {
        TopoDS_Face of = wire_face(pln, outer);
        if (!of.IsNull()) outer_area = std::abs(shape::area(of));
    }
    // Overlapping interior wires (two AF hexes) make MakeFace over-punch.
    // Two or more holes: boolean-fuse then cut so the union is one hole.
    if (holes.size() >= 2) {
        TopoDS_Shape cut = cut_holes_from_outer(pln, outer, holes);
        if (!cut.IsNull()) return cut;
    }
    if (!face.IsNull() && (holes.empty() || std::abs(shape::area(face)) < outer_area - 1e-4))
        return face;
    if (!face.IsNull() && std::abs(shape::area(face)) >= outer_area - 1e-6) {
        TopoDS_Shape alt = try_build(false);
        if (!alt.IsNull() && std::abs(shape::area(alt)) < outer_area - 1e-6) face = alt;
    }
    if (!holes.empty()) {
        TopoDS_Shape cut = cut_holes_from_outer(pln, outer, holes);
        if (!cut.IsNull()) return cut;
    }
    return face;
}

std::vector<TopoDS_Shape> nest_solid_contours(const gp_Pln& pln,
                                              const std::vector<TopoDS_Face>& simple_faces,
                                              const std::vector<TopoDS_Wire>& wires,
                                              std::string* err) {
    std::vector<double> areas;
    areas.reserve(simple_faces.size());
    for (const auto& f : simple_faces) areas.push_back(shape::area(f));

    std::vector<int> parent(simple_faces.size(), -1);
    for (size_t i = 0; i < simple_faces.size(); ++i) {
        gp_Pnt ci = face_com(simple_faces[i]);
        int best = -1;
        double best_area = 1e300;
        for (size_t j = 0; j < simple_faces.size(); ++j) {
            if (i == j) continue;
            if (areas[j] <= areas[i] + 1e-9) continue;
            if (!point_inside_face(simple_faces[j], ci)) continue;
            if (areas[j] < best_area) {
                best_area = areas[j];
                best = static_cast<int>(j);
            }
        }
        parent[i] = best;
    }

    std::vector<TopoDS_Shape> contours;
    for (size_t i = 0; i < simple_faces.size(); ++i) {
        if (parent[i] != -1) continue;
        std::vector<TopoDS_Wire> holes;
        for (size_t j = 0; j < simple_faces.size(); ++j) {
            if (parent[j] == static_cast<int>(i)) holes.push_back(wires[j]);
        }
        TopoDS_Shape face = holes.empty() ? TopoDS_Shape(simple_faces[i])
                                          : face_with_holes(pln, wires[i], holes);
        if (face.IsNull()) {
            if (err) *err = "contour with holes failed";
            return {};
        }
        contours.push_back(face);
    }
    sort_faces_by_area(contours);
    return contours;
}

// SW Selected Contours for sketches whose edges share arcs (circle + chord,
// pliers head circle + nose). Split a padded planar face by every sketch edge
// and keep interior regions; leftover frame (touches the pad) is discarded.
std::vector<TopoDS_Shape> contours_by_planar_split(const gp_Pln& pln, const gp_Ax2& ax,
                                                   const std::vector<TopoDS_Edge>& edges,
                                                   std::string* err) {
    if (edges.empty()) return {};
    Bnd_Box box;
    for (const auto& e : edges) BRepBndLib::Add(e, box);
    if (box.IsVoid()) return {};
    box.Enlarge(1.0);
    double xmin, ymin, zmin, xmax, ymax, zmax;
    box.Get(xmin, ymin, zmin, xmax, ymax, zmax);
    gp_Pnt corners[8] = {{xmin, ymin, zmin}, {xmax, ymin, zmin}, {xmin, ymax, zmin},
                         {xmax, ymax, zmin}, {xmin, ymin, zmax}, {xmax, ymin, zmax},
                         {xmin, ymax, zmax}, {xmax, ymax, zmax}};
    gp_Pnt o = ax.Location();
    gp_Vec xv(ax.XDirection()), yv(ax.YDirection());
    double umin = 1e300, umax = -1e300, vmin = 1e300, vmax = -1e300;
    for (const auto& c : corners) {
        gp_Vec d(o, c);
        const double u = d.Dot(xv), v = d.Dot(yv);
        umin = std::min(umin, u);
        umax = std::max(umax, u);
        vmin = std::min(vmin, v);
        vmax = std::max(vmax, v);
    }
    const double span = std::max(umax - umin, vmax - vmin);
    const double m = span * 0.35 + 2.0;
    umin -= m;
    umax += m;
    vmin -= m;
    vmax += m;
    auto at = [&](double u, double v) {
        return gp_Pnt(o.XYZ() + xv.XYZ() * u + yv.XYZ() * v);
    };
    BRepBuilderAPI_MakePolygon poly(at(umin, vmin), at(umax, vmin), at(umax, vmax),
                                    at(umin, vmax), true);
    if (!poly.IsDone()) {
        if (err) *err = "contour pad failed";
        return {};
    }
    BRepBuilderAPI_MakeFace pad(pln, poly.Wire());
    if (!pad.IsDone()) {
        if (err) *err = "contour pad face failed";
        return {};
    }

    sx::occt::ShapeList args, tools;
    args.Append(pad.Face());
    for (const auto& e : edges) tools.Append(e);
    Bnd_Box pad_box_pre;
    BRepBndLib::Add(pad.Face(), pad_box_pre);
    double diag = shape_bbox_diag(pad.Face());
    for (const auto& e : edges) diag = std::max(diag, shape_bbox_diag(e));
    TopoDS_Shape split_shape =
        split_with_bounded_fuzzy(args, tools, diag, pad_box_pre, span);
    if (split_shape.IsNull()) {
        if (err) *err = "planar contour split failed";
        return {};
    }

    Bnd_Box pad_box;
    BRepBndLib::Add(pad.Face(), pad_box);
    double px0, py0, pz0, px1, py1, pz1;
    pad_box.Get(px0, py0, pz0, px1, py1, pz1);
    const double tolb = std::max(1e-4, span * 1e-4);

    std::vector<TopoDS_Face> simple_faces;
    std::vector<TopoDS_Wire> wires;
    std::vector<TopoDS_Shape> split_faces;
    for (TopExp_Explorer ex(split_shape, TopAbs_FACE); ex.More(); ex.Next())
        split_faces.push_back(ex.Current());
    sort_faces_by_area(split_faces);
    for (const auto& sh : split_faces) {
        TopoDS_Face f = TopoDS::Face(sh);
        Bnd_Box fb;
        BRepBndLib::Add(f, fb);
        double fx0, fy0, fz0, fx1, fy1, fz1;
        fb.Get(fx0, fy0, fz0, fx1, fy1, fz1);
        int hits = 0;
        if (std::abs(fx0 - px0) < tolb) ++hits;
        if (std::abs(fy0 - py0) < tolb) ++hits;
        if (std::abs(fz0 - pz0) < tolb) ++hits;
        if (std::abs(fx1 - px1) < tolb) ++hits;
        if (std::abs(fy1 - py1) < tolb) ++hits;
        if (std::abs(fz1 - pz1) < tolb) ++hits;
        // Leftover frame matches the pad bbox on most sides.
        if (hits >= 4) continue;
        if (shape::area(f) < 1e-8) continue;
        simple_faces.push_back(f);
        wires.push_back(BRepTools::OuterWire(f));
    }
    if (simple_faces.empty()) {
        if (err) *err = "no solid contours";
        return {};
    }
    return nest_solid_contours(pln, simple_faces, wires, err);
}

bool face_has_inner_wire(const TopoDS_Shape& s) {
    if (s.IsNull() || s.ShapeType() != TopAbs_FACE) return false;
    std::vector<TopoDS_Wire> ws;
    for (TopExp_Explorer wx(TopoDS::Face(s), TopAbs_WIRE); wx.More(); wx.Next())
        ws.push_back(TopoDS::Wire(wx.Current()));
    return ws.size() > 1;
}

bool any_face_has_inner_wire(const std::vector<TopoDS_Shape>& faces) {
    for (const auto& f : faces) {
        if (face_has_inner_wire(f)) return true;
    }
    return false;
}

void note_rule(std::vector<std::string>* report, const std::string& id) {
    if (report) report->push_back(id);
}

std::vector<TopoDS_Shape> drop_faces_smaller_than(std::vector<TopoDS_Shape> faces, double min_mm2,
                                                 std::vector<std::string>* report) {
    if (!(min_mm2 > 0.0) || faces.size() < 2) return faces;
    double max_a = 0.0;
    for (const auto& f : faces) max_a = std::max(max_a, std::abs(shape::area(f)));
    if (max_a < min_mm2) return faces;
    std::vector<TopoDS_Shape> out;
    out.reserve(faces.size());
    bool dropped = false;
    for (const auto& f : faces) {
        if (std::abs(shape::area(f)) < min_mm2) {
            dropped = true;
            continue;
        }
        out.push_back(f);
    }
    if (dropped) {
        note_rule(report, "drop_faces_smaller_than " + std::to_string(static_cast<int>(min_mm2)) +
                              " mm2");
    }
    return out;
}

bool com_inside_circle(const gp_Pnt& p, const std::vector<CircPad>& circs) {
    for (const auto& c : circs) {
        if (c.r > 0.5 && p.Distance(c.c) < c.r - 0.2) return true;
    }
    return false;
}

// Hex leftover cells (~6.5 mm²) sit inside Ø33. A disjoint r=3 disk
// (area ~28) is itself a CircPad, not a sliver of a larger one.
bool sliver_inside_larger_pad(const gp_Pnt& com, double area,
                              const std::vector<CircPad>& circs, double min_mm2) {
    if (!(min_mm2 > 0.0) || area >= min_mm2) return false;
    for (const auto& c : circs) {
        if (!(c.r > 0.5) || com.Distance(c.c) >= c.r - 0.2) continue;
        const double pad = kPi * c.r * c.r;
        if (area < 0.25 * pad) return true;
    }
    return false;
}


// Named rule drop_slivers_inside_circle_pads: leftover cells inside a
// larger circle pad are not Selected Contours.
std::vector<TopoDS_Shape> drop_circle_slivers(std::vector<TopoDS_Shape> faces,
                                              const std::vector<CircPad>& circs,
                                              bool enable, double min_mm2,
                                              std::vector<std::string>* report) {
    if (!enable || circs.empty() || faces.size() < 2) return faces;
    std::vector<TopoDS_Shape> out;
    out.reserve(faces.size());
    bool dropped = false;
    for (const auto& f : faces) {
        const double a = std::abs(shape::area(f));
        if (sliver_inside_larger_pad(face_com(f), a, circs, min_mm2)) {
            dropped = true;
            continue;
        }
        out.push_back(f);
    }
    if (dropped) note_rule(report, "drop_slivers_inside_circle_pads");
    sort_faces_by_area(out);
    return out;
}

// Walk A14 Power Trim opens hex sides, so nest never sees hole wires and the
// Ø33 reads as a full disc (~823). Vertices of the two AF hexes still sit on
// a common circumradius; rebuild those polygons so overlapping holes punch.
std::vector<TopoDS_Wire> recover_concentric_polygon_holes(
    const gp_Ax2& ax, const std::vector<CircPad>& circs,
    const std::vector<PntSeg>& segs) {
    std::vector<TopoDS_Wire> extra;
    const gp_Vec xd(ax.XDirection()), yd(ax.YDirection());
    auto ang = [&](const gp_Pnt& p, const gp_Pnt& c) {
        gp_Vec v(c, p);
        return std::atan2(v.Dot(yd), v.Dot(xd));
    };
    auto make_closed = [&](const std::vector<gp_Pnt>& pts) -> TopoDS_Wire {
        if (pts.size() < 3) return {};
        BRepBuilderAPI_MakePolygon poly;
        for (const auto& p : pts) poly.Add(p);
        poly.Close();
        if (!poly.IsDone()) return {};
        return poly.Wire();
    };
    for (const auto& circ : circs) {
        if (!(circ.r > 1.0)) continue;
        std::vector<gp_Pnt> interior;
        auto consider = [&](const gp_Pnt& p) {
            const double d = p.Distance(circ.c);
            if (d < 0.5 || d > circ.r - 0.25) return;
            for (const auto& q : interior)
                if (p.Distance(q) < 0.12) return;
            interior.push_back(p);
        };
        for (const auto& s : segs) {
            consider(s.a);
            consider(s.b);
        }
        if (interior.size() < 6) continue;
        std::vector<char> claimed(interior.size(), 0);
        std::vector<int> best_idx;
        double best_r = -1.0;
        for (int i = 0; i < static_cast<int>(interior.size()); ++i) {
            if (claimed[static_cast<size_t>(i)]) continue;
            const double ri = interior[static_cast<size_t>(i)].Distance(circ.c);
            std::vector<int> idx;
            for (int j = 0; j < static_cast<int>(interior.size()); ++j) {
                const double rj = interior[static_cast<size_t>(j)].Distance(circ.c);
                if (std::abs(rj - ri) < 0.3) {
                    idx.push_back(j);
                    claimed[static_cast<size_t>(j)] = 1;
                }
            }
            if (static_cast<int>(idx.size()) >= 6 && ri > best_r) {
                best_r = ri;
                best_idx = std::move(idx);
            }
        }
        if (best_idx.size() < 6) continue;
        std::vector<gp_Pnt> ring;
        ring.reserve(best_idx.size());
        for (int i : best_idx) ring.push_back(interior[static_cast<size_t>(i)]);
        std::sort(ring.begin(), ring.end(), [&](const gp_Pnt& a, const gp_Pnt& b) {
            return ang(a, circ.c) < ang(b, circ.c);
        });
        const int n = static_cast<int>(ring.size());
        if (n != 6 && n != 12) continue;
        const double step = 2.0 * 3.14159265358979323846 / static_cast<double>(n);
        bool regular = true;
        for (int i = 0; i < n; ++i) {
            double a0 = ang(ring[static_cast<size_t>(i)], circ.c);
            double a1 = ang(ring[static_cast<size_t>((i + 1) % n)], circ.c);
            double d = a1 - a0;
            if (d < 0.0) d += 2.0 * 3.14159265358979323846;
            if (std::abs(d - step) > 0.14) {
                regular = false;
                break;
            }
        }
        if (!regular) continue;
        int hex_sides = 0;
        for (const auto& s : segs) {
            if (std::abs(s.a.Distance(s.b) - best_r) > 0.6) continue;
            bool a_on = false, b_on = false;
            for (const auto& p : ring) {
                if (s.a.Distance(p) < 0.2) a_on = true;
                if (s.b.Distance(p) < 0.2) b_on = true;
            }
            if (a_on && b_on) ++hex_sides;
        }
        if (hex_sides < 3) continue;
        const int nhex = n / 6;
        for (int h = 0; h < nhex; ++h) {
            std::vector<gp_Pnt> hex;
            hex.reserve(6);
            for (int k = 0; k < 6; ++k)
                hex.push_back(ring[static_cast<size_t>(h + k * nhex)]);
            TopoDS_Wire w = make_closed(hex);
            if (!w.IsNull()) extra.push_back(w);
        }
    }
    return extra;
}

// Punch recovered hexes into the concentric circle pad only — they must not
// enter nest as first-class faces (a leftover C copy can steal them as holes
// and the Ø33 then loses one hex, area 314 instead of 275).
std::vector<TopoDS_Shape> punch_recovered_into_circles(
    std::vector<TopoDS_Shape> faces, const gp_Pln& pln,
    const std::vector<CircPad>& circs, const std::vector<TopoDS_Wire>& holes) {
    if (faces.empty() || holes.empty() || circs.empty()) return faces;
    TopoDS_Shape cutter;
    for (const auto& h : holes) {
        TopoDS_Face hf = wire_face(pln, h);
        if (hf.IsNull()) continue;
        if (cutter.IsNull()) {
            cutter = hf;
            continue;
        }
        if (!fuse_with_bounded_fuzzy(cutter, hf)) continue;
    }
    if (cutter.IsNull()) return faces;
    for (auto& f : faces) {
        const gp_Pnt c = face_com(f);
        bool on_circ = false;
        for (const auto& circ : circs) {
            if (c.Distance(circ.c) < 1.0) {
                on_circ = true;
                break;
            }
        }
        if (!on_circ) continue;
        const double before = std::abs(shape::area(f));
        TopoDS_Shape punched = cut_with_bounded_fuzzy(f, cutter);
        if (punched.IsNull()) continue;
        TopoDS_Shape ring = largest_face_below(punched, before);
        if (!ring.IsNull() && std::abs(shape::area(ring)) < before - 1e-4) f = ring;
    }
    sort_faces_by_area(faces);
    return faces;
}

// A leftover elliptical-arc fragment can chain a second C that sits inside
// the real C. One Selected Contour per pad.
std::vector<TopoDS_Shape> drop_contained_duplicates(std::vector<TopoDS_Shape> faces) {
    if (faces.size() < 2) return faces;
    auto aabb_inside = [](const TopoDS_Shape& inner, const TopoDS_Shape& outer) {
        Bnd_Box bi, bo;
        BRepBndLib::Add(inner, bi);
        BRepBndLib::Add(outer, bo);
        if (bi.IsVoid() || bo.IsVoid()) return false;
        double ix0, iy0, iz0, ix1, iy1, iz1;
        double ox0, oy0, oz0, ox1, oy1, oz1;
        bi.Get(ix0, iy0, iz0, ix1, iy1, iz1);
        bo.Get(ox0, oy0, oz0, ox1, oy1, oz1);
        constexpr double eps = 0.4;
        return ix0 >= ox0 - eps && iy0 >= oy0 - eps && iz0 >= oz0 - eps &&
               ix1 <= ox1 + eps && iy1 <= oy1 + eps && iz1 <= oz1 + eps;
    };
    std::vector<char> drop(faces.size(), 0);
    for (size_t i = 0; i < faces.size(); ++i) {
        if (drop[i] || faces[i].ShapeType() != TopAbs_FACE) continue;
        for (size_t j = 0; j < faces.size(); ++j) {
            if (i == j || drop[j]) continue;
            if (std::abs(shape::area(faces[j])) >= std::abs(shape::area(faces[i])) - 1e-6)
                continue;
            if (!aabb_inside(faces[j], faces[i])) continue;
            if (!point_inside_face(TopoDS::Face(faces[i]), face_com(faces[j]))) continue;
            drop[j] = 1;
        }
    }
    std::vector<TopoDS_Shape> out;
    out.reserve(faces.size());
    for (size_t i = 0; i < faces.size(); ++i)
        if (!drop[i]) out.push_back(faces[i]);
    sort_faces_by_area(out);
    return out;
}

// A near-vertical (or other) chord whose ends sit on two other lines and
// also on the same ellipse is a trim artifact: the curve already spans
// those T-junctions. Keeping it as a splitter steals the west seat
// (handle xmin ~24 instead of 22.94) and adds a ~1400 mm² lens (A21).
bool point_on_line_uv(double x, double y, double x0, double y0, double x1, double y1,
                     double tol) {
    const double dx = x1 - x0, dy = y1 - y0;
    const double len2 = dx * dx + dy * dy;
    if (len2 < 1e-18) return std::hypot(x - x0, y - y0) <= tol;
    const double t = ((x - x0) * dx + (y - y0) * dy) / len2;
    if (t < -1e-6 || t > 1.0 + 1e-6) return false;
    return std::hypot(x - (x0 + t * dx), y - (y0 + t * dy)) <= tol;
}

double dist_to_ellipse_uv(double x, double y, double cx, double cy, double rx, double ry,
                          double ang) {
    const double ca = std::cos(ang), sa = std::sin(ang);
    const double dx = x - cx, dy = y - cy;
    const double xl = dx * ca + dy * sa;
    const double yl = -dx * sa + dy * ca;
    const double t = std::atan2(yl / ry, xl / rx);
    const double u = rx * std::cos(t), v = ry * std::sin(t);
    const double qx = cx + u * ca - v * sa;
    const double qy = cy + u * sa + v * ca;
    return std::hypot(x - qx, y - qy);
}

bool param_on_arc_span(double t, double sa, double ea) {
    double e = ea;
    if (e < sa) e += kTwoPi;
    double tt = t;
    while (tt < sa - 1e-9) tt += kTwoPi;
    while (tt > e + 1e-9) tt -= kTwoPi;
    return tt >= sa - 1e-9 && tt <= e + 1e-9;
}

// Nested holes punch the 12-point (area 275). Handle lines only appear in
// the planar split. Add those exterior pads; skip leftover hex cells, the
// hole's own cell (COM inside the un-punched outer), and C-fragments.
std::vector<TopoDS_Shape> nest_plus_split_outers(const gp_Pln& pln,
                                                 const std::vector<TopoDS_Shape>& nested,
                                                 const std::vector<TopoDS_Shape>& split,
                                                 const std::vector<CircPad>& circs,
                                                 const SketchRegionRules& rules,
                                                 SketchRegionRuleReport* report) {
    std::vector<TopoDS_Face> outers;
    for (const auto& n : nested) {
        if (!face_has_inner_wire(n)) continue;
        TopoDS_Face of = wire_face(pln, BRepTools::OuterWire(TopoDS::Face(n)));
        if (!of.IsNull()) outers.push_back(of);
    }
    auto inside = [&](const gp_Pnt& p, const TopoDS_Shape& s) {
        if (s.IsNull() || s.ShapeType() != TopAbs_FACE) return false;
        return point_inside_face(TopoDS::Face(s), p);
    };
    // Named rule drop_faces_smaller_than: a small closed chain must not hide
    // a larger split pad. Disabled when every face is below the threshold
    // (R=2 spline sweep ~12 mm² is the intended contour).
    const double min_a = rules.drop_smaller_than_mm2;
    double max_a = 0.0;
    for (const auto& n : nested) max_a = std::max(max_a, std::abs(shape::area(n)));
    for (const auto& f : split) max_a = std::max(max_a, std::abs(shape::area(f)));
    const bool drop_small = min_a > 0.0 && max_a >= min_a;
    std::vector<TopoDS_Shape> out;
    bool dropped_small = false;
    for (const auto& n : nested) {
        if (!drop_small || std::abs(shape::area(n)) >= min_a) out.push_back(n);
        else dropped_small = true;
    }
    for (const auto& f : split) {
        const double a = std::abs(shape::area(f));
        if (drop_small && a < min_a) {
            dropped_small = true;
            continue;
        }
        const gp_Pnt c = face_com(f);
        if (com_inside_circle(c, circs)) continue;
        bool skip = false;
        for (const auto& n : nested) {
            if (std::abs(shape::area(n)) + 1.0 < a) continue;
            if (inside(c, n)) {
                skip = true;
                break;
            }
        }
        if (skip) continue;
        for (const auto& d : outers) {
            if (std::abs(shape::area(d)) + 1.0 < a) continue;
            if (inside(c, d)) {
                skip = true;
                break;
            }
        }
        if (skip) continue;
        out.push_back(f);
    }
    if (dropped_small) {
        note_rule(report ? &report->applied : nullptr,
                  "drop_faces_smaller_than " + std::to_string(static_cast<int>(min_a)) + " mm2");
    }
    sort_faces_by_area(out);
    return out;
}

// Collect closed wires the same way profile_face does (shared by contour APIs).

}  // namespace region_detail

using namespace region_detail;

std::vector<TopoDS_Shape> Sketch::contour_faces_impl(std::string* err, bool* stray_open,
                                                     bool prefer_split, bool allow_split,
                                                     const SketchRegionRules& rules,
                                                     SketchRegionRuleReport* report) const {
    if (stray_open) *stray_open = false;
    // Build closed wires (same chaining as profile_face), then classify
    // nesting: nested → holes; disjoint → separate Selected Contours solids.
    const auto n = plane_.normal();
    gp_Pln pln(gp_Pnt(plane_.origin[0], plane_.origin[1], plane_.origin[2]),
               gp_Dir(n[0], n[1], n[2]));
    gp_Dir xd(plane_.x_dir[0], plane_.x_dir[1], plane_.x_dir[2]);
    gp_Dir nd(n[0], n[1], n[2]);
    gp_Ax2 ax(gp_Pnt(plane_.origin[0], plane_.origin[1], plane_.origin[2]), nd, xd);
    auto to3d = [&](double u, double v) {
        gp_Pnt o = ax.Location();
        gp_XYZ x = ax.XDirection().XYZ(), y = ax.YDirection().XYZ();
        return gp_Pnt(o.XYZ() + x * u + y * v);
    };
    auto p = [&](const SketchEntity& e, size_t i) { return params_[e.params[i]]; };

    struct Segment {
        gp_Pnt start, end;
        TopoDS_Edge edge;
        bool used = false;
    };
    std::vector<const SketchEntity*> drawn;
    for (const auto& e : entities_)
        if (!e.construction && e.type != SketchEntityType::Point) drawn.push_back(&e);

    if (drawn.size() == 1 && drawn[0]->type == SketchEntityType::Circle) {
        const auto& e = *drawn[0];
        gp_Circ circ(gp_Ax2(to3d(p(e, 0), p(e, 1)), nd, xd), p(e, 2));
        TopoDS_Edge edge = BRepBuilderAPI_MakeEdge(circ).Edge();
        TopoDS_Wire wire = BRepBuilderAPI_MakeWire(edge).Wire();
        BRepBuilderAPI_MakeFace mf(pln, wire);
        if (!mf.IsDone()) {
            if (err) *err = "circle contour failed";
            return {};
        }
        return {mf.Face()};
    }
    if (drawn.size() == 1 && drawn[0]->type == SketchEntityType::Ellipse) {
        auto axes = ellipse_axes(drawn[0]->id);
        if (!axes) {
            if (err) *err = "ellipse params missing";
            return {};
        }
        const double cx = (*axes)[0], cy = (*axes)[1], rx = (*axes)[2], ry = (*axes)[3],
                     ang = (*axes)[4];
        gp_XYZ xell = ax.XDirection().XYZ() * std::cos(ang) + ax.YDirection().XYZ() * std::sin(ang);
        gp_Elips el(gp_Ax2(to3d(cx, cy), nd, gp_Dir(xell)), rx, ry);
        TopoDS_Edge edge = BRepBuilderAPI_MakeEdge(el).Edge();
        TopoDS_Wire wire = BRepBuilderAPI_MakeWire(edge).Wire();
        BRepBuilderAPI_MakeFace mf(pln, wire);
        if (!mf.IsDone()) {
            if (err) *err = "ellipse contour failed";
            return {};
        }
        return {mf.Face()};
    }

    auto ellipse_uv_param = [&](double x, double y, double cx, double cy, double rx,
                                double ry, double ang) {
        const double ca = std::cos(ang), sa = std::sin(ang);
        const double dx = x - cx, dy = y - cy;
        const double xl = dx * ca + dy * sa;
        const double yl = -dx * sa + dy * ca;
        return std::atan2(yl / ry, xl / rx);
    };
    auto ellipse_uv_at = [&](double t, double cx, double cy, double rx, double ry,
                             double ang) {
        const double ca = std::cos(ang), sa = std::sin(ang);
        const double u = rx * std::cos(t), v = ry * std::sin(t);
        return std::array<double, 2>{cx + u * ca - v * sa, cy + u * sa + v * ca};
    };
    auto redundant_curve_bridge = [&](const SketchEntity& line) {
        const double ax = p(line, 0), ay = p(line, 1), bx = p(line, 2), by = p(line, 3);
        bool on_curve = false;
        for (const auto* cp : drawn) {
            if (cp->type != SketchEntityType::Ellipse
                && cp->type != SketchEntityType::EllipticalArc)
                continue;
            auto axes = ellipse_axes(cp->id);
            if (!axes) continue;
            const double cx = (*axes)[0], cy = (*axes)[1], rx = (*axes)[2], ry = (*axes)[3],
                         ang = (*axes)[4];
            // 1.5 mm covers the walk's leftover west cap at x≈24 vs the
            // y=+10 seat at 22.94, without eating a real circle-chord.
            if (dist_to_ellipse_uv(ax, ay, cx, cy, rx, ry, ang) > 1.5) continue;
            if (dist_to_ellipse_uv(bx, by, cx, cy, rx, ry, ang) > 1.5) continue;
            if (cp->type == SketchEntityType::EllipticalArc && cp->params.size() >= 7) {
                const double sa = p(*cp, 5), ea = p(*cp, 6);
                const double ta = ellipse_uv_param(ax, ay, cx, cy, rx, ry, ang);
                const double tb = ellipse_uv_param(bx, by, cx, cy, rx, ry, ang);
                if (!param_on_arc_span(ta, sa, ea) || !param_on_arc_span(tb, sa, ea))
                    continue;
            }
            on_curve = true;
            break;
        }
        if (!on_curve) return false;
        const SketchEntity* a_line = nullptr;
        const SketchEntity* b_line = nullptr;
        for (const auto* other : drawn) {
            if (other->id == line.id || other->type != SketchEntityType::Line) continue;
            if (point_on_line_uv(ax, ay, p(*other, 0), p(*other, 1), p(*other, 2),
                                 p(*other, 3), 0.05))
                a_line = other;
            if (point_on_line_uv(bx, by, p(*other, 0), p(*other, 1), p(*other, 2),
                                 p(*other, 3), 0.05))
                b_line = other;
        }
        return a_line != nullptr && b_line != nullptr && a_line != b_line;
    };

    std::vector<Segment> segs;
    std::vector<TopoDS_Wire> circle_wires;
    for (const auto* ep : drawn) {
        const auto& e = *ep;
        if (e.type == SketchEntityType::Line) {
            if (redundant_curve_bridge(e)) continue;
            gp_Pnt a = to3d(p(e, 0), p(e, 1)), b = to3d(p(e, 2), p(e, 3));
            if (a.Distance(b) < 1e-9) continue;
            segs.push_back({a, b, BRepBuilderAPI_MakeEdge(a, b).Edge()});
        } else if (e.type == SketchEntityType::Arc) {
            gp_Pnt a = to3d(p(e, 5), p(e, 6)), b = to3d(p(e, 7), p(e, 8));
            double sa = p(e, 3), ea = p(e, 4);
            double sa_fix = sa, ea_fix = ea;
            if (arc_angles_from_endpoints(p(e, 0), p(e, 1), sa, ea, p(e, 5), p(e, 6),
                                          p(e, 7), p(e, 8), sa_fix, ea_fix)) {
                sa = sa_fix;
                ea = ea_fix;
            }
            if (ea < sa) ea += kTwoPi;
            gp_Circ circ(gp_Ax2(to3d(p(e, 0), p(e, 1)), nd, xd), p(e, 2));
            TopoDS_Edge edge;
            Handle(Geom_Circle) gc = new Geom_Circle(circ);
            Handle(Geom_TrimmedCurve) tr = new Geom_TrimmedCurve(gc, sa, ea);
            BRepBuilderAPI_MakeEdge mk(tr);
            if (mk.IsDone()) {
                edge = mk.Edge();
            } else {
                double mid_angle = 0.5 * (sa + ea);
                gp_Pnt m = to3d(p(e, 0) + p(e, 2) * std::cos(mid_angle),
                                p(e, 1) + p(e, 2) * std::sin(mid_angle));
                GC_MakeArcOfCircle mk3(a, m, b);
                if (!mk3.IsDone()) continue;
                edge = BRepBuilderAPI_MakeEdge(mk3.Value()).Edge();
            }
            segs.push_back({a, b, edge});
        } else if (e.type == SketchEntityType::Spline) {
            TopoDS_Edge edge = spline_edge(e.id);
            if (edge.IsNull()) continue;
            auto fits = spline_fit_points(e.id);
            gp_Pnt a = to3d(fits.front()[0], fits.front()[1]);
            gp_Pnt b = to3d(fits.back()[0], fits.back()[1]);
            segs.push_back({a, b, edge});
        } else if (e.type == SketchEntityType::Circle) {
            gp_Circ circ(gp_Ax2(to3d(p(e, 0), p(e, 1)), nd, xd), p(e, 2));
            TopoDS_Edge edge = BRepBuilderAPI_MakeEdge(circ).Edge();
            circle_wires.push_back(BRepBuilderAPI_MakeWire(edge).Wire());
        } else if (e.type == SketchEntityType::Ellipse) {
            auto axes = ellipse_axes(e.id);
            if (!axes) continue;
            const double cx = (*axes)[0], cy = (*axes)[1], rx = (*axes)[2], ry = (*axes)[3],
                         ang = (*axes)[4];
            gp_XYZ xell = ax.XDirection().XYZ() * std::cos(ang) + ax.YDirection().XYZ() * std::sin(ang);
            gp_Elips el(gp_Ax2(to3d(cx, cy), nd, gp_Dir(xell)), rx, ry);
            TopoDS_Edge edge = BRepBuilderAPI_MakeEdge(el).Edge();
            circle_wires.push_back(BRepBuilderAPI_MakeWire(edge).Wire());
        } else if (e.type == SketchEntityType::EllipticalArc && e.params.size() >= 11) {
            auto axes = ellipse_axes(e.id);
            if (!axes) continue;
            const double cx = (*axes)[0], cy = (*axes)[1], rx = (*axes)[2], ry = (*axes)[3],
                         ang = (*axes)[4];
            gp_XYZ xell = ax.XDirection().XYZ() * std::cos(ang) + ax.YDirection().XYZ() * std::sin(ang);
            gp_Elips el(gp_Ax2(to3d(cx, cy), nd, gp_Dir(xell)), rx, ry);
            Handle(Geom_Ellipse) ge = new Geom_Ellipse(el);
            double sa = p(e, 5), ea = p(e, 6);
            if (ea < sa) ea += kTwoPi;
            std::vector<double> cuts{sa, ea};
            for (const auto* lp : drawn) {
                if (lp->type != SketchEntityType::Line) continue;
                for (int end : {0, 2}) {
                    const double x = p(*lp, static_cast<size_t>(end));
                    const double y = p(*lp, static_cast<size_t>(end + 1));
                    if (dist_to_ellipse_uv(x, y, cx, cy, rx, ry, ang) > 0.05) continue;
                    const double t = ellipse_uv_param(x, y, cx, cy, rx, ry, ang);
                    if (!param_on_arc_span(t, sa, ea)) continue;
                    double tt = t;
                    while (tt < sa - 1e-9) tt += kTwoPi;
                    if (tt > sa + 1e-4 && tt < ea - 1e-4) cuts.push_back(tt);
                }
            }
            std::sort(cuts.begin(), cuts.end());
            cuts.erase(std::unique(cuts.begin(), cuts.end(),
                                   [](double a, double b) { return std::abs(a - b) < 1e-6; }),
                       cuts.end());
            auto push_piece = [&](double t0, double t1) {
                if (t1 - t0 < 1e-6) return;
                Handle(Geom_TrimmedCurve) tr = new Geom_TrimmedCurve(ge, t0, t1);
                BRepBuilderAPI_MakeEdge mk(tr);
                if (!mk.IsDone()) return;
                auto uv0 = ellipse_uv_at(t0, cx, cy, rx, ry, ang);
                auto uv1 = ellipse_uv_at(t1, cx, cy, rx, ry, ang);
                segs.push_back({to3d(uv0[0], uv0[1]), to3d(uv1[0], uv1[1]), mk.Edge()});
            };
            if (cuts.size() < 2) {
                gp_Pnt a = to3d(p(e, 7), p(e, 8));
                gp_Pnt b = to3d(p(e, 9), p(e, 10));
                Handle(Geom_TrimmedCurve) tr = new Geom_TrimmedCurve(ge, sa, ea);
                BRepBuilderAPI_MakeEdge mk(tr);
                if (mk.IsDone()) segs.push_back({a, b, mk.Edge()});
            } else {
                for (size_t i = 1; i < cuts.size(); ++i) push_piece(cuts[i - 1], cuts[i]);
            }
        }
    }
    if (segs.empty() && circle_wires.empty()) {
        if (err) *err = "no profile entities in sketch";
        return {};
    }

    // 1e-6 loses float32 arc-angle round-trips (r=60 → ~6e-6 mm). 0.05 mm is
    // still tiny on millimetre parts and matches the pre-revolve endpoint weld.
    constexpr double tol = 0.05;
    std::vector<TopoDS_Edge> all_edges;
    for (const auto& s : segs) all_edges.push_back(s.edge);
    for (const auto& cw : circle_wires) {
        std::vector<TopoDS_Edge> es;
        for (TopExp_Explorer ex(cw, TopAbs_EDGE); ex.More(); ex.Next())
            es.push_back(TopoDS::Edge(ex.Current()));
        sort_edges_stable(es);
        for (const auto& e : es) all_edges.push_back(e);
    }
    std::vector<CircPad> circs;
    for (const auto* ep : drawn) {
        if (ep->type != SketchEntityType::Circle) continue;
        circs.push_back({to3d(p(*ep, 0), p(*ep, 1)), p(*ep, 2)});
    }
    std::vector<TopoDS_Wire> wires;
    struct OpenEnds {
        gp_Pnt a, b;
    };
    std::vector<OpenEnds> opens;
    auto unused = [&]() -> Segment* {
        for (auto& s : segs)
            if (!s.used) return &s;
        return nullptr;
    };
    while (Segment* seed = unused()) {
        std::vector<Segment*> chain{seed};
        seed->used = true;
        gp_Pnt loop_start = seed->start;
        gp_Pnt cursor = seed->end;
        bool progressing = true;
        while (progressing && cursor.Distance(loop_start) > tol) {
            progressing = false;
            for (auto& s : segs) {
                if (s.used) continue;
                if (s.start.Distance(cursor) < tol) {
                    chain.push_back(&s);
                    cursor = s.end;
                } else if (s.end.Distance(cursor) < tol) {
                    chain.push_back(&s);
                    cursor = s.start;
                } else {
                    continue;
                }
                s.used = true;
                progressing = true;
                break;
            }
        }
        if (cursor.Distance(loop_start) > tol) {
            opens.push_back({loop_start, cursor});
            continue;
        }
        BRepBuilderAPI_MakeWire mk_wire;
        for (auto* s : chain) mk_wire.Add(s->edge);
        TopoDS_Wire w;
        if (mk_wire.IsDone()) {
            w = mk_wire.Wire();
        } else {
            Handle(ShapeExtend_WireData) wd = new ShapeExtend_WireData();
            for (auto* s : chain) wd->Add(s->edge);
            ShapeFix_Wire fix;
            fix.Load(wd);
            fix.SetPrecision(tol);
            fix.ClosedWireMode() = true;
            fix.FixConnectedMode() = 1;
            fix.Perform();
            fix.FixConnected(tol);
            fix.FixClosed(tol);
            w = fix.Wire();
            if (w.IsNull()) {
                if (err) *err = "wire construction failed";
                return {};
            }
        }
        wires.push_back(w);
    }
    for (auto& cw : circle_wires) wires.push_back(cw);
    std::vector<TopoDS_Wire> recovered;
    {
        std::vector<PntSeg> psegs;
        psegs.reserve(segs.size());
        for (const auto& s : segs) psegs.push_back({s.start, s.end});
        recovered = recover_concentric_polygon_holes(ax, circs, psegs);
    }
    auto finish_contours = [&](std::vector<TopoDS_Shape> fs) {
        fs = punch_recovered_into_circles(std::move(fs), pln, circs, recovered);
        fs = drop_contained_duplicates(std::move(fs));
        return drop_circle_slivers(std::move(fs), circs, rules.drop_slivers_inside_circle_pads,
                                   rules.drop_smaller_than_mm2,
                                   report ? &report->applied : nullptr);
    };

    bool shared_opens = false;
    if (!opens.empty()) {
        TopoDS_Compound closed_comp;
        BRep_Builder bb;
        bb.MakeCompound(closed_comp);
        int nclosed = 0;
        for (const auto& w : wires) {
            bb.Add(closed_comp, w);
            ++nclosed;
        }
        auto on_closed = [&](const gp_Pnt& p) {
            if (nclosed == 0) return false;
            TopoDS_Vertex v = BRepBuilderAPI_MakeVertex(p).Vertex();
            BRepExtrema_DistShapeShape ds(v, closed_comp);
            return ds.IsDone() && ds.Value() < 0.05;
        };
        bool shared = nclosed > 0;
        for (const auto& oc : opens) {
            if (!on_closed(oc.a) || !on_closed(oc.b)) {
                shared = false;
                break;
            }
        }
        shared_opens = shared;
        if (!wires.empty()) {
            // Dangling chains only. Shared opens (chord, pliers, leftover hex
            // on Ø33) still nest or split below so overlapping hex holes punch.
            if (!shared && stray_open) *stray_open = true;
        } else if (!shared) {
            if (err) *err = "profile has an open loop";
            return {};
        } else {
            auto split = contours_by_planar_split(pln, ax, all_edges, err);
            if (!split.empty()) return finish_contours(std::move(split));
            if (err) *err = "profile has an open loop";
            return {};
        }
    }

    if (wires.empty()) {
        if (err) *err = "no closed profile";
        return {};
    }

    std::vector<TopoDS_Face> simple_faces;
    for (const auto& w : wires) {
        BRepBuilderAPI_MakeFace mf(pln, w);
        if (!mf.IsDone()) {
            if (err) *err = "contour face failed";
            return {};
        }
        simple_faces.push_back(mf.Face());
    }

    auto contours = nest_solid_contours(pln, simple_faces, wires, err);
    auto split = contours_by_planar_split(pln, ax, all_edges, nullptr);
    auto max_area = [](const std::vector<TopoDS_Shape>& fs) {
        double m = 0.0;
        for (const auto& f : fs) m = std::max(m, std::abs(shape::area(f)));
        return m;
    };
    const double split_a = max_area(split);
    const double chain_a = max_area(contours);
    auto sliverless = drop_circle_slivers(split, circs, rules.drop_slivers_inside_circle_pads,
                                          rules.drop_smaller_than_mm2,
                                          report ? &report->applied : nullptr);
    if (any_face_has_inner_wire(contours) && !contours.empty())
        return finish_contours(nest_plus_split_outers(pln, contours, split, circs, rules, report));
    if (shared_opens && !sliverless.empty())
        return finish_contours(std::move(sliverless));
    if (prefer_split && split_a >= chain_a * 0.8 && !sliverless.empty())
        return finish_contours(std::move(sliverless));
    if (allow_split && split_a > chain_a * 1.2)
        return finish_contours(std::move(sliverless));
    if (contours.empty()) {
        if (!sliverless.empty()) return finish_contours(std::move(sliverless));
        if (err && err->empty()) *err = "no solid contours";
        return {};
    }
    return finish_contours(std::move(contours));
}

namespace {

bool uv_near(const std::array<double, 2>& a, const std::array<double, 2>& b) {
    return std::hypot(a[0] - b[0], a[1] - b[1]) <= 1e-9;
}

void append_uv(std::vector<std::array<double, 2>>& loop, const std::array<double, 2>& p) {
    if (!loop.empty() && uv_near(loop.back(), p)) return;
    loop.push_back(p);
}

void sample_wire_uv(const TopoDS_Wire& wire, const TopoDS_Face& face, double deflection,
                    const gp_Pnt& origin, const gp_Vec& x_dir, const gp_Vec& y_dir,
                    std::vector<std::array<double, 2>>& loop) {
    auto project = [&](const gp_Pnt& p) {
        gp_Vec d(origin, p);
        return std::array<double, 2>{d.Dot(x_dir), d.Dot(y_dir)};
    };
    auto take_edge = [&](const TopoDS_Edge& edge) {
        BRepAdaptor_Curve curve(edge);
        std::vector<gp_Pnt> pts;
        if (curve.GetType() == GeomAbs_Line) {
            pts.push_back(curve.Value(curve.FirstParameter()));
            pts.push_back(curve.Value(curve.LastParameter()));
        } else {
            try {
                GCPnts_QuasiUniformDeflection samp(curve, deflection);
                if (samp.IsDone()) {
                    for (int i = 1; i <= samp.NbPoints(); ++i)
                        pts.push_back(samp.Value(i));
                }
            } catch (...) {
            }
            if (pts.size() < 2) {
                pts.clear();
                pts.push_back(curve.Value(curve.FirstParameter()));
                pts.push_back(curve.Value(curve.LastParameter()));
            }
            // A full circle at deflection 0.05 is dozens of points; tiny
            // circles (and short arcs the sampler under-samples) clamp to 48.
            if (curve.GetType() == GeomAbs_Circle && static_cast<int>(pts.size()) < 48) {
                const double u0 = curve.FirstParameter();
                const double u1 = curve.LastParameter();
                const double span = std::abs(u1 - u0);
                const bool full = std::abs(span - 6.283185307179586) < 1e-4;
                pts.clear();
                constexpr int n = 48;
                const int last = full ? n - 1 : n;
                for (int i = 0; i <= last; ++i) {
                    const double u =
                        u0 + (u1 - u0) * (static_cast<double>(i) / static_cast<double>(n));
                    pts.push_back(curve.Value(u));
                }
            }
        }
        if (edge.Orientation() == TopAbs_REVERSED) std::reverse(pts.begin(), pts.end());
        for (const auto& p : pts) append_uv(loop, project(p));
    };
    bool any = false;
    for (BRepTools_WireExplorer exp(wire, face); exp.More(); exp.Next()) {
        any = true;
        take_edge(TopoDS::Edge(exp.Current()));
    }
    if (!any) {
        std::vector<TopoDS_Edge> es;
        for (TopExp_Explorer ex(wire, TopAbs_EDGE); ex.More(); ex.Next())
            es.push_back(TopoDS::Edge(ex.Current()));
        sort_edges_stable(es);
        for (const auto& e : es) take_edge(e);
    }
    if (loop.size() >= 2 && uv_near(loop.front(), loop.back())) loop.pop_back();
}

}  // namespace

std::vector<Sketch::ContourOutline> Sketch::contour_outlines(double deflection,
                                                            std::string* err) const {
    auto faces = contour_faces(err);
    if (faces.empty()) return {};
    if (!(deflection > 0.0)) deflection = 0.05;
    const gp_Pnt origin(plane_.origin[0], plane_.origin[1], plane_.origin[2]);
    const gp_Vec x_dir(plane_.x_dir[0], plane_.x_dir[1], plane_.x_dir[2]);
    const gp_Vec y_dir(plane_.y_dir[0], plane_.y_dir[1], plane_.y_dir[2]);
    std::vector<ContourOutline> out;
    out.reserve(faces.size());
    for (const auto& shape : faces) {
        if (shape.ShapeType() != TopAbs_FACE) continue;
        const TopoDS_Face face = TopoDS::Face(shape);
        const TopoDS_Wire outer_wire = BRepTools::OuterWire(face);
        ContourOutline region;
        region.area = shape::area(face);
        std::vector<TopoDS_Wire> ws;
        for (TopExp_Explorer wx(face, TopAbs_WIRE); wx.More(); wx.Next())
            ws.push_back(TopoDS::Wire(wx.Current()));
        std::stable_sort(ws.begin(), ws.end(), [](const TopoDS_Wire& a, const TopoDS_Wire& b) {
            std::vector<std::string> ka, kb;
            for (TopExp_Explorer ex(a, TopAbs_EDGE); ex.More(); ex.Next())
                ka.push_back(edge_sort_key(TopoDS::Edge(ex.Current())));
            for (TopExp_Explorer ex(b, TopAbs_EDGE); ex.More(); ex.Next())
                kb.push_back(edge_sort_key(TopoDS::Edge(ex.Current())));
            std::sort(ka.begin(), ka.end());
            std::sort(kb.begin(), kb.end());
            return ka < kb;
        });
        for (const auto& wire : ws) {
            std::vector<std::array<double, 2>> loop;
            sample_wire_uv(wire, face, deflection, origin, x_dir, y_dir, loop);
            if (wire.IsSame(outer_wire)) region.outer = std::move(loop);
            else region.holes.push_back(std::move(loop));
        }
        if (!region.outer.empty()) {
            double minx = region.outer[0][0], miny = region.outer[0][1];
            double maxx = minx, maxy = miny;
            for (const auto& p : region.outer) {
                minx = std::min(minx, p[0]);
                miny = std::min(miny, p[1]);
                maxx = std::max(maxx, p[0]);
                maxy = std::max(maxy, p[1]);
            }
            region.min = {minx, miny};
            region.size = {maxx - minx, maxy - miny};
            region.center = {(minx + maxx) * 0.5, (miny + maxy) * 0.5};
        }
        out.push_back(std::move(region));
    }
    return out;
}

TopoDS_Shape Sketch::profile_face_selected(const std::vector<int>& indices,
                                           std::string* err) const {
    return profile_face_selected(indices, {}, err);
}

TopoDS_Shape Sketch::profile_face_selected(const std::vector<int>& indices,
                                           const TopoDS_Shape& host_face,
                                           std::string* err) const {
    return profile_face_selected(indices, host_face, {}, nullptr, err);
}

TopoDS_Shape Sketch::profile_face_selected(const std::vector<int>& indices,
                                           const TopoDS_Shape& host_face,
                                           const SketchRegionRules& rules,
                                           SketchRegionRuleReport* report,
                                           std::string* err) const {
    auto arranged = SketchRegions::arrange(*this, host_face);
    auto contours = arranged.faces;
    if (contours.empty()) {
        if (err) *err = arranged.error.empty() ? "no contours" : arranged.error;
        return {};
    }
    std::vector<int> grown = indices;
    if (!grown.empty() && rules.grow_adjacent_sliver_mm2 > 0.0) {
        const double kSliver = rules.grow_adjacent_sliver_mm2;
        std::set<int> want(grown.begin(), grown.end());
        auto aabb_touch = [](const TopoDS_Shape& a, const TopoDS_Shape& b) {
            Bnd_Box ba, bb;
            BRepBndLib::Add(a, ba);
            BRepBndLib::Add(b, bb);
            if (ba.IsVoid() || bb.IsVoid()) return false;
            ba.Enlarge(0.2);
            return !ba.IsOut(bb);
        };
        // Hex leftovers sit inside the ring AABB. Absorbing them fills the
        // 12-point. Chord crumbs that bridge handle-to-head stick out.
        auto aabb_inside = [](const TopoDS_Shape& inner, const TopoDS_Shape& outer) {
            Bnd_Box bi, bo;
            BRepBndLib::Add(inner, bi);
            BRepBndLib::Add(outer, bo);
            if (bi.IsVoid() || bo.IsVoid()) return false;
            double ix0, iy0, iz0, ix1, iy1, iz1;
            double ox0, oy0, oz0, ox1, oy1, oz1;
            bi.Get(ix0, iy0, iz0, ix1, iy1, iz1);
            bo.Get(ox0, oy0, oz0, ox1, oy1, oz1);
            constexpr double eps = 0.05;
            return ix0 >= ox0 - eps && iy0 >= oy0 - eps && iz0 >= oz0 - eps &&
                   ix1 <= ox1 + eps && iy1 <= oy1 + eps && iz1 <= oz1 + eps;
        };
        bool progressed = true;
        while (progressed) {
            progressed = false;
            for (int i = 0; i < static_cast<int>(contours.size()); ++i) {
                if (want.count(i)) continue;
                const double a = shape::area(contours[static_cast<size_t>(i)]);
                if (a <= 0.0 || a >= kSliver) continue;
                for (int j : want) {
                    if (j < 0 || j >= static_cast<int>(contours.size())) continue;
                    const TopoDS_Shape& sliver = contours[static_cast<size_t>(i)];
                    const TopoDS_Shape& pad = contours[static_cast<size_t>(j)];
                    if (aabb_inside(sliver, pad)) continue;
                    if (!aabb_touch(sliver, pad)) continue;
                    want.insert(i);
                    progressed = true;
                    break;
                }
            }
        }
        grown.assign(want.begin(), want.end());
        if (want.size() > indices.size()) {
            note_rule(report ? &report->applied : nullptr,
                      "grow_adjacent_slivers_smaller_than " +
                          std::to_string(static_cast<int>(kSliver)) + " mm2");
        }
    }
    std::vector<TopoDS_Shape> picked;
    std::vector<int> valid;
    valid.reserve(grown.size());
    for (int idx : grown) {
        if (idx >= 0 && idx < static_cast<int>(contours.size())) {
            valid.push_back(idx);
        }
    }
    // Named rule fallback_all_if_empty_selection: a stale Convert index
    // must not delete the body.
    if (valid.empty()) {
        if (rules.fallback_all_if_empty_selection) {
            note_rule(report ? &report->applied : nullptr, "fallback_all_if_empty_selection");
            picked = contours;
        }
    } else {
        for (int idx : valid) {
            picked.push_back(contours[static_cast<size_t>(idx)]);
        }
    }
    if (picked.size() == 1) return picked[0];
    TopoDS_Compound comp;
    BRep_Builder builder;
    builder.MakeCompound(comp);
    for (const auto& f : picked) builder.Add(comp, f);
    return comp;
}

}  // namespace sx
