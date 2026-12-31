#include "sx/clearance_gauge.hpp"

#include "features/ops.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include "sx/occt_types.hpp"
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include "sx/simcore_link.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <sstream>

#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/exact_value.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"
#include "sx/tessellate.hpp"

namespace sx {
namespace {

std::string lower_copy(std::string_view s) {
    std::string o(s);
    for (char& c : o) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return o;
}

std::string trim_copy(std::string_view s) {
    size_t a = 0, b = s.size();
    while (a < b && std::isspace(static_cast<unsigned char>(s[a]))) ++a;
    while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1]))) --b;
    return std::string(s.substr(a, b - a));
}

TopoDS_Shape try_fuse(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    auto hb = feature_ops::HonestBoolean::fuse(a, b);
    if (feature_ops::HonestBoolean::usable(hb.shape)) return hb.shape;
    BRepAlgoAPI_Fuse fuse(a, b);
    if (fuse.IsDone() && shape::is_valid(fuse.Shape())) return fuse.Shape();
    return a;
}

TopoDS_Shape try_cut(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    auto hb = feature_ops::HonestBoolean::cut(a, b);
    if (feature_ops::HonestBoolean::usable(hb.shape)) return hb.shape;
    BRepAlgoAPI_Cut cut(a, b);
    if (cut.IsDone() && shape::is_valid(cut.Shape())) return cut.Shape();
    return a;
}

TopoDS_Shape chamfer_first_layer(const TopoDS_Shape& s, double dist) {
    if (s.IsNull() || dist < 1e-6) return s;
    BRepFilletAPI_MakeChamfer mk(s);
    int added = 0;
    for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next()) {
        const TopoDS_Edge e = TopoDS::Edge(ex.Current());
        BRepAdaptor_Curve c(e);
        gp_Pnt p;
        gp_Vec t;
        const double mid = 0.5 * (c.FirstParameter() + c.LastParameter());
        c.D1(mid, p, t);
        if (p.Z() > dist * 1.5) continue;
        if (std::abs(t.Z()) > 0.35 * t.Magnitude()) continue;
        mk.Add(dist, e);
        ++added;
    }
    if (added == 0) return s;
    mk.Build();
    if (!mk.IsDone()) return s;
    TopoDS_Shape out = mk.Shape();
    return shape::is_valid(out) ? out : s;
}

// 7-segment raised digit (hundredths: 50, 40, …). Proud of the plate.
TopoDS_Shape digit_solid(int d, double ox, double oy, double oz) {
    const double w = 2.6, h = 5.2, t = 0.45, th = 0.55;
    auto bar = [&](double x, double y, double dx, double dy) {
        shape::Placement p;
        p.origin = {ox + x, oy + y, oz};
        return shape::make_box(dx, dy, th, p);
    };
    const double xm = 0.0, xw = w - t;
    const double y0 = 0.0, ym = 0.5 * (h - t), y1 = h - t;
    TopoDS_Shape g;
    auto add = [&](bool on, const TopoDS_Shape& bit) {
        if (!on) return;
        g = try_fuse(g, bit);
    };
    const bool a = d == 0 || d == 2 || d == 3 || d == 5 || d == 6 || d == 7 || d == 8 || d == 9;
    const bool b = d == 0 || d == 1 || d == 2 || d == 3 || d == 4 || d == 7 || d == 8 || d == 9;
    const bool c = d == 0 || d == 1 || d == 3 || d == 4 || d == 5 || d == 6 || d == 7 || d == 8 || d == 9;
    const bool e = d == 0 || d == 2 || d == 6 || d == 8;
    const bool f = d == 0 || d == 4 || d == 5 || d == 6 || d == 8 || d == 9;
    const bool gg = d == 2 || d == 3 || d == 4 || d == 5 || d == 6 || d == 8 || d == 9;
    const bool dd = d == 0 || d == 2 || d == 3 || d == 5 || d == 6 || d == 8 || d == 9;
    add(a, bar(xm, y1, w, t));
    add(b, bar(xw, ym, t, 0.5 * h));
    add(c, bar(xw, y0, t, 0.5 * h));
    add(dd, bar(xm, y0, w, t));
    add(e, bar(xm, y0, t, 0.5 * h));
    add(f, bar(xm, ym, t, 0.5 * h));
    add(gg, bar(xm, ym, w, t));
    return g;
}

TopoDS_Shape label_solid(int hundredths, double ox, double oy, double oz) {
    const int tens = hundredths / 10;
    const int ones = hundredths % 10;
    TopoDS_Shape a = digit_solid(tens, ox, oy, oz);
    TopoDS_Shape b = digit_solid(ones, ox + 3.4, oy, oz);
    return try_fuse(a, b);
}

std::string plug_name(double gap) {
    char buf[32];
    std::snprintf(buf, sizeof(buf), "gauge_plug_%.2f", gap);
    return buf;
}

}  // namespace

std::vector<double> default_gauge_gaps() {
    return {0.50, 0.40, 0.30, 0.20, 0.15};
}

ClearanceGaugeSpec parse_gauge_spec(const nlohmann::json& j) {
    ClearanceGaugeSpec s;
    if (!j.is_object()) return s;
    if (j.contains("gaps_mm") && j["gaps_mm"].is_array() && !j["gaps_mm"].empty()) {
        s.gaps_mm.clear();
        for (const auto& g : j["gaps_mm"]) {
            if (g.is_number()) s.gaps_mm.push_back(g.get<double>());
        }
        if (s.gaps_mm.empty()) s.gaps_mm = default_gauge_gaps();
    }
    auto num = [&](const char* k, double& dst) {
        if (j.contains(k) && j[k].is_number()) dst = j[k].get<double>();
    };
    num("plug_radius_mm", s.plug_radius_mm);
    num("plate_height_mm", s.plate_height_mm);
    num("pitch_mm", s.pitch_mm);
    num("plate_margin_mm", s.plate_margin_mm);
    num("plate_depth_mm", s.plate_depth_mm);
    num("coupon_nominal_mm", s.coupon_nominal_mm);
    if (j.contains("include_coupon") && j["include_coupon"].is_boolean())
        s.include_coupon = j["include_coupon"].get<bool>();
    if (j.contains("coupon_fit") && j["coupon_fit"].is_string())
        s.coupon_fit = j["coupon_fit"].get<std::string>();
    return s;
}

namespace {

struct BuiltGauge {
    TopoDS_Shape base;
    std::vector<TopoDS_Shape> plugs;
    std::vector<double> gaps;
};

BuiltGauge build_solids(const ClearanceGaugeSpec& spec, double chamfer_mm) {
    BuiltGauge out;
    out.gaps = spec.gaps_mm.empty() ? default_gauge_gaps() : spec.gaps_mm;
    const int n = static_cast<int>(out.gaps.size());
    const double R = spec.plug_radius_mm;
    const double H = spec.plate_height_mm;
    const double pitch = spec.pitch_mm;
    const double margin = spec.plate_margin_mm;
    const double depth = spec.plate_depth_mm;
    const double length = 2.0 * margin + pitch * std::max(0, n - 1);
    shape::Placement plate;
    plate.origin = {-margin, -0.5 * depth, 0.0};
    TopoDS_Shape base = shape::make_box(length, depth, H, plate);

    for (int i = 0; i < n; ++i) {
        const double gap = out.gaps[static_cast<size_t>(i)];
        const double x = pitch * i;
        const double y = 0.0;
        shape::Placement sock;
        sock.origin = {x, y, -1.0};
        TopoDS_Shape cutter = shape::make_cylinder(R + gap, H + 2.0, sock);
        base = try_cut(base, cutter);

        shape::Placement plug;
        plug.origin = {x, y, 0.0};
        TopoDS_Shape p = shape::make_cylinder(R, H - 1.0, plug);
        p = chamfer_first_layer(p, chamfer_mm);
        out.plugs.push_back(p);

        TopoDS_Shape lab = label_solid(static_cast<int>(std::lround(gap * 100.0)),
                                       x - 3.4, -0.5 * depth + 1.2, H);
        if (!lab.IsNull()) base = try_fuse(base, lab);
    }
    base = chamfer_first_layer(base, chamfer_mm);
    out.base = base;
    return out;
}

void ensure_plug_slots(Feature& f, size_t n, Document& doc) {
    if (f.output_bodies.size() > n) {
        for (size_t i = n; i < f.output_bodies.size(); ++i) {
            if (doc.body(f.output_bodies[i])) doc.remove_body(f.output_bodies[i]);
        }
        f.output_bodies.resize(n);
    } else {
        while (f.output_bodies.size() < n) f.output_bodies.push_back(EntityId::generate());
    }
}

}  // namespace

bool feature_ops::apply_clearance_gauge(ApplyCtx& ctx) {
    const ClearanceGaugeSpec spec = parse_gauge_spec(ctx.params);
    const double chamfer = ctx.doc.active_fit_profile().first_layer_chamfer_mm;
    // Calibration updates named-fit holes, not the printed gauge. Skip a
    // rebuild when gaps/chamfer are unchanged so downstream regen stays < 2 s.
    const Body* existing = ctx.doc.body(ctx.feature.output_body);
    bool plugs_ok = !ctx.feature.output_bodies.empty();
    for (const auto& id : ctx.feature.output_bodies) {
        if (!ctx.doc.body(id)) {
            plugs_ok = false;
            break;
        }
    }
    if (existing && !existing->shape.IsNull() && plugs_ok) {
        const auto& prev = ctx.feature.params;
        auto same_num = [&](const char* k, double v) {
            if (!prev.contains(k) || !prev[k].is_number()) return false;
            return std::abs(prev[k].get<double>() - v) < 1e-12;
        };
        bool same = same_num("plug_radius_mm", spec.plug_radius_mm) &&
                    same_num("plate_height_mm", spec.plate_height_mm) &&
                    same_num("pitch_mm", spec.pitch_mm) &&
                    same_num("plate_margin_mm", spec.plate_margin_mm) &&
                    same_num("plate_depth_mm", spec.plate_depth_mm);
        if (same && prev.contains("gaps_mm") && prev["gaps_mm"].is_array() &&
            prev["gaps_mm"].size() == spec.gaps_mm.size()) {
            same = true;
            for (size_t i = 0; i < spec.gaps_mm.size(); ++i) {
                if (!prev["gaps_mm"][i].is_number() ||
                    std::abs(prev["gaps_mm"][i].get<double>() - spec.gaps_mm[i]) > 1e-12)
                    same = false;
            }
        } else {
            same = false;
        }
        const double prev_ch = prev.value("built_chamfer_mm", chamfer);
        if (same && std::abs(prev_ch - chamfer) < 1e-9) return true;
    }
    BuiltGauge g = build_solids(spec, chamfer);
    if (g.base.IsNull() || !shape::is_valid(g.base)) return ctx.fail("gauge base failed");
    if (g.plugs.size() != spec.gaps_mm.size() && g.plugs.size() != default_gauge_gaps().size())
        return ctx.fail("gauge plugs failed");
    ensure_plug_slots(ctx.feature, g.plugs.size(), ctx.doc);
    feature_ops::put_body(ctx.doc, ctx.feature.output_body, g.base, "gauge_base");
    for (size_t i = 0; i < g.plugs.size(); ++i) {
        if (g.plugs[i].IsNull() || !shape::is_valid(g.plugs[i]))
            return ctx.fail("gauge plug failed");
        feature_ops::put_body(ctx.doc, ctx.feature.output_bodies[i], g.plugs[i],
                              plug_name(g.gaps[i]));
    }
    ctx.feature.params["built_chamfer_mm"] = chamfer;
    return true;
}

bool insert_clearance_gauge(Document& doc, const ClearanceGaugeSpec& spec,
                            ClearanceGaugeResult* out, std::string* err) {
    FeatureGraph& graph = doc.graph();
    EntityId gauge_fid;
    for (const auto& f : graph.timeline()) {
        if (f.type == FeatureType::ClearanceGauge) {
            gauge_fid = f.id;
            break;
        }
    }
    nlohmann::json params = {
        {"gaps_mm", spec.gaps_mm},
        {"plug_radius_mm", spec.plug_radius_mm},
        {"plate_height_mm", spec.plate_height_mm},
        {"pitch_mm", spec.pitch_mm},
        {"plate_margin_mm", spec.plate_margin_mm},
        {"plate_depth_mm", spec.plate_depth_mm},
        {"include_coupon", spec.include_coupon},
        {"coupon_fit", spec.coupon_fit},
        {"coupon_nominal_mm", spec.coupon_nominal_mm},
    };
    if (gauge_fid.is_null()) {
        Feature f;
        f.type = FeatureType::ClearanceGauge;
        f.name = "Clearance gauge";
        f.params = params;
        const size_t n = spec.gaps_mm.empty() ? default_gauge_gaps().size() : spec.gaps_mm.size();
        f.output_bodies.resize(n);
        for (auto& id : f.output_bodies) id = EntityId::generate();
        gauge_fid = graph.add(std::move(f));
    } else {
        graph.set_params(gauge_fid, params);
        Feature* f = graph.feature(gauge_fid);
        if (f) {
            const size_t n = spec.gaps_mm.empty() ? default_gauge_gaps().size() : spec.gaps_mm.size();
            while (f->output_bodies.size() < n) f->output_bodies.push_back(EntityId::generate());
        }
    }

    EntityId coupon_fid;
    EntityId hole_fid;
    if (spec.include_coupon) {
        for (const auto& f : graph.timeline()) {
            if (f.name == "fit_coupon" && f.type == FeatureType::Primitive) coupon_fid = f.id;
            if (f.name == "fit_coupon_hole" && f.type == FeatureType::Hole) hole_fid = f.id;
        }
        if (coupon_fid.is_null()) {
            Feature box;
            box.type = FeatureType::Primitive;
            box.name = "fit_coupon";
            box.params = {{"kind", "box"},
                          {"a", 20.0},
                          {"b", 20.0},
                          {"c", 10.0},
                          {"origin", nlohmann::json::array({180.0, -10.0, 0.0})}};
            coupon_fid = graph.add(std::move(box));
        }
        if (hole_fid.is_null()) {
            Feature hole;
            hole.type = FeatureType::Hole;
            hole.name = "fit_coupon_hole";
            hole.params = {{"target", coupon_fid.str()},
                           {"type", "simple"},
                           {"position", nlohmann::json::array({190.0, 0.0, 10.0})},
                           {"direction", nlohmann::json::array({0.0, 0.0, -1.0})},
                           {"nominal", spec.coupon_nominal_mm},
                           {"fit", spec.coupon_fit},
                           {"depth", 0.0}};
            hole_fid = graph.add(std::move(hole));
        }
    }

    if (!graph.regenerate(doc, err)) return false;
    const Feature* gf = graph.feature(gauge_fid);
    if (!gf) {
        if (err) *err = "missing gauge feature";
        return false;
    }
    if (out) {
        *out = {};
        out->feature = gauge_fid;
        out->base = gf->output_body;
        const auto gaps = spec.gaps_mm.empty() ? default_gauge_gaps() : spec.gaps_mm;
        for (size_t i = 0; i < gf->output_bodies.size() && i < gaps.size(); ++i) {
            GaugeStation st;
            st.gap_mm = gaps[i];
            st.plug = gf->output_bodies[i];
            out->stations.push_back(st);
        }
        if (!coupon_fid.is_null()) {
            const Feature* cf = graph.feature(coupon_fid);
            if (cf) out->coupon = cf->output_body;
        }
        out->coupon_hole = hole_fid;
        measure_gauge_gaps(doc, out);
    }
    return true;
}

bool measure_gauge_gaps(const Document& doc, ClearanceGaugeResult* io, double linear_mm,
                        double angular_rad) {
    if (!io) return false;
    const Body* base = doc.body(io->base);
    if (!base) return false;
    PrintTriMesh bm;
    try {
        bm = tessellate_print(doc, io->base, linear_mm, angular_rad);
    } catch (...) {
        return false;
    }
    bool all_ok = true;
    for (auto& st : io->stations) {
        st.ok = false;
        st.measured_mm = 0.0;
        const Body* plug = doc.body(st.plug);
        if (!plug) {
            all_ok = false;
            continue;
        }
        PrintTriMesh pm;
        try {
            pm = tessellate_print(doc, st.plug, linear_mm, angular_rad);
        } catch (...) {
            all_ok = false;
            continue;
        }
        double dist = 0.0;
        int32_t clash = 0;
        if (simcore_mesh_clearance(bm.positions.data(), bm.positions.size() / 3, bm.indices.data(),
                                   bm.indices.size() / 3, pm.positions.data(),
                                   pm.positions.size() / 3, pm.indices.data(),
                                   pm.indices.size() / 3, &dist, &clash) != SIMCORE_OK) {
            all_ok = false;
            continue;
        }
        if (clash != 0) dist = 0.0;
        st.measured_mm = dist;
        st.ok = std::abs(dist - st.gap_mm) <= kGaugeGapTolMm;
        if (!st.ok) all_ok = false;
    }
    return all_ok;
}

FitCalibration calibration_from_freed_gap(double freed_gap_mm) {
    FitCalibration c;
    if (!(freed_gap_mm > 0.0) || !std::isfinite(freed_gap_mm) || freed_gap_mm > 2.0) {
        c.error = "freed gap must be between 0 and 2 mm per side";
        return c;
    }
    c.ok = true;
    c.freed_gap_mm = freed_gap_mm;
    c.slide_mm = freed_gap_mm;
    c.snug_mm = std::max(0.05, freed_gap_mm - 0.10);
    c.press_mm = std::clamp(freed_gap_mm - 0.20, 0.00, 0.05);
    c.free_mm = freed_gap_mm + 0.10;
    c.hole_compensation_mm = std::clamp(freed_gap_mm * 0.4, 0.05, 0.20);
    char buf[48];
    std::snprintf(buf, sizeof(buf), "%.2f freed", freed_gap_mm);
    c.phrase = buf;
    return c;
}

FitCalibration parse_fit_calibration(std::string_view text) {
    FitCalibration c;
    c.phrase = trim_copy(text);
    std::string t = lower_copy(c.phrase);
    if (t.empty()) {
        c.error = "empty calibration";
        return c;
    }
    // Checklist: "0.50,0.40,0.30 freed" → smallest number.
    std::vector<double> nums;
    std::string cur;
    auto flush = [&] {
        if (cur.empty()) return;
        ExactValue ev = parse_exact(cur, {}, ExactKind::Length);
        if (ev.ok) nums.push_back(ev.value);
        cur.clear();
    };
    for (char ch : t) {
        if (std::isdigit(static_cast<unsigned char>(ch)) || ch == '.' || ch == '/' || ch == '-')
            cur.push_back(ch);
        else
            flush();
    }
    flush();
    if (nums.empty()) {
        c.error = "no gap number in calibration";
        return c;
    }
    const double freed = *std::min_element(nums.begin(), nums.end());
    c = calibration_from_freed_gap(freed);
    c.phrase = trim_copy(text);
    return c;
}

void apply_calibration(PrinterFitProfile& p, const FitCalibration& cal) {
    if (!cal.ok) return;
    p.press_mm = cal.press_mm;
    p.snug_mm = cal.snug_mm;
    p.slide_mm = cal.slide_mm;
    p.free_mm = cal.free_mm;
    p.hole_compensation_mm = cal.hole_compensation_mm;
}

nlohmann::json calibration_json(const FitCalibration& cal) {
    return {{"ok", cal.ok},
            {"freed_gap_mm", cal.freed_gap_mm},
            {"phrase", cal.phrase},
            {"error", cal.error},
            {"press_mm", cal.press_mm},
            {"snug_mm", cal.snug_mm},
            {"slide_mm", cal.slide_mm},
            {"free_mm", cal.free_mm},
            {"hole_compensation_mm", cal.hole_compensation_mm},
            {"fits_label", "per side"}};
}

nlohmann::json gauge_result_json(const ClearanceGaugeResult& r) {
    nlohmann::json stations = nlohmann::json::array();
    for (const auto& st : r.stations) {
        stations.push_back({{"gap_mm", st.gap_mm},
                            {"plug", st.plug.str()},
                            {"measured_mm", st.measured_mm},
                            {"ok", st.ok}});
    }
    return {{"feature", r.feature.str()},
            {"base", r.base.str()},
            {"coupon", r.coupon.str()},
            {"coupon_hole", r.coupon_hole.str()},
            {"stations", stations}};
}

}  // namespace sx
