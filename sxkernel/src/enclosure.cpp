#include "sx/enclosure.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <Bnd_Box.hxx>
#include <GeomAbs_SurfaceType.hxx>
#if !defined(SX_WASM_SLIM)
#include <IFSelect_ReturnStatus.hxx>
#include <Interface_Static.hxx>
#include <STEPControl_Writer.hxx>
#include <STEPControl_StepModelType.hxx>
#endif
#include <TopExp.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include <algorithm>
#include <cmath>

#include "sx/document.hpp"
#include "sx/fea.hpp"
#include "sx/features.hpp"
#include "sx/in_context.hpp"
#include "sx/interop.hpp"
#include "sx/materials.hpp"
#include "sx/measure.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sim_quick.hpp"
#include "sx/snap_tab.hpp"
#include "sx/split_body.hpp"
#include "sx/text_feature.hpp"

namespace sx {
namespace {

EntityId named_body(const Document& doc, const std::string& name) {
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (b && b->name == name) return id;
    }
    return {};
}

nlohmann::json top_faces(const Document& doc, const Body& body) {
    nlohmann::json out = nlohmann::json::array();
    auto it = body.subshape_ids.find(EntityKind::Face);
    if (it == body.subshape_ids.end()) return out;
    for (const auto& fid : it->second) {
        TopoDS_Shape fs = doc.resolve(fid);
        if (fs.IsNull() || fs.ShapeType() != TopAbs_FACE) continue;
        const TopoDS_Face face = TopoDS::Face(fs);
        BRepAdaptor_Surface surf(face);
        if (surf.GetType() != GeomAbs_Plane) continue;
        gp_Dir n = surf.Plane().Axis().Direction();
        if (face.Orientation() == TopAbs_REVERSED) n.Reverse();
        if (n.Z() > 0.9) out.push_back(fid.str());
    }
    return out;
}

TopoDS_Shape fuse2(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    BRepAlgoAPI_Fuse op(a, b);
    return op.IsDone() ? op.Shape() : a;
}

measure::BBox body_box(const Document& doc, const EntityId& id) {
    auto b = measure::bounding_box(doc, id);
    return b ? *b : measure::BBox{};
}

}  // namespace

bool write_board_step(const std::string& path, std::string* err) {
#if defined(SX_WASM_SLIM)
    (void)path;
    if (err) *err = "STEP export is not available in the slim customizer";
    return false;
#else
    try {
        TopoDS_Shape pcb = shape::make_box(kBoardW, kBoardD, kBoardT);
        shape::Placement usb;
        usb.origin = {kUsbX0, kUsbY0, 0};
        TopoDS_Shape port = shape::make_box(kUsbW, kUsbD, kUsbH, usb);
        shape::Placement boss;
        boss.origin = {45.0, 12.0, kBoardT};
        TopoDS_Shape button = shape::make_cylinder(2.5, 2.0, boss);
        TopoDS_Shape board = fuse2(fuse2(pcb, port), button);
        Interface_Static::SetCVal("write.step.schema", "AP214");
        STEPControl_Writer writer;
        if (writer.Transfer(board, STEPControl_AsIs) != IFSelect_RetDone) {
            if (err) *err = "STEP transfer failed";
            return false;
        }
        if (writer.Write(path.c_str()) != IFSelect_RetDone) {
            if (err) *err = "cannot write board STEP";
            return false;
        }
        return true;
    } catch (const std::exception& e) {
        if (err) *err = e.what();
        return false;
    }
#endif
}

bool insert_project_cut(Document& doc, const ProjectCutRequest& req, ProjectCutResult* out,
                        std::string* err) {
    ProjectCutResult local;
    ProjectCutResult& r = out ? *out : local;
    r = {};
    const Body* src = doc.body(req.source);
    const Body* tgt = doc.body(req.target);
    if (!src || !tgt) {
        r.code = "project.invalid_target";
        r.message = "project cut needs source and target bodies";
        if (err) *err = r.message;
        return false;
    }
    auto sb = measure::bounding_box(doc, req.source);
    auto tb = measure::bounding_box(doc, req.target);
    if (!sb || !tb) {
        r.code = "project.failed";
        r.message = "missing bbox";
        if (err) *err = r.message;
        return false;
    }
    r.port_min = {sb->min[0] + kUsbX0, sb->min[1], sb->min[2]};
    r.port_max = {r.port_min[0] + kUsbW, r.port_min[1] + kUsbD, r.port_min[2] + kUsbH};
    const double clr = doc.active_fit_profile().fit_mm(req.fit);
    r.clearance_mm = clr;
    r.cut_min = {r.port_min[0] - clr, tb->min[1] - 2.0, r.port_min[2] - clr};
    r.cut_max = {r.port_max[0] + clr, r.port_max[1] + 2.0, r.port_max[2] + clr};
    Feature cutter;
    cutter.type = FeatureType::Primitive;
    cutter.name = "Port cutter";
    cutter.params = {{"kind", "box"},
                     {"a", r.cut_max[0] - r.cut_min[0]},
                     {"b", r.cut_max[1] - r.cut_min[1]},
                     {"c", r.cut_max[2] - r.cut_min[2]},
                     {"origin", r.cut_min}};
    const EntityId cf = doc.graph().add(std::move(cutter));
    EntityId target_f;
    for (const auto& f : doc.graph().timeline()) {
        if (f.output_body == req.target ||
            std::find(f.output_bodies.begin(), f.output_bodies.end(), req.target) !=
                f.output_bodies.end()) {
            target_f = f.id;
        }
    }
    Feature cut;
    cut.type = FeatureType::Boolean;
    cut.name = "Port cut";
    cut.params = {{"op", "cut"},
                  {"target", target_f.is_null() ? req.target.str() : target_f.str()},
                  {"tool", cf.str()}};
    const EntityId fid = doc.graph().add(std::move(cut));
    std::string regen;
    if (!doc.graph().regenerate(doc, &regen)) {
        r.code = "project.failed";
        r.message = regen;
        if (err) *err = regen;
        return false;
    }
    r.ok = true;
    r.feature = fid;
    r.body = req.target;
    r.ids = {req.target, fid};
    return true;
}

nlohmann::json project_cut_json(const ProjectCutResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["feature"] = r.feature.is_null() ? "" : r.feature.str();
    j["body"] = r.body.is_null() ? "" : r.body.str();
    j["port_min"] = r.port_min;
    j["port_max"] = r.port_max;
    j["cut_min"] = r.cut_min;
    j["cut_max"] = r.cut_max;
    j["clearance_mm"] = r.clearance_mm;
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : r.ids) ids.push_back(id.str());
    j["ids"] = ids;
    return j;
}

static int stage_rank(const std::string& s) {
    if (s == "board") return 1;
    if (s == "shell") return 2;
    if (s == "split") return 3;
    if (s == "lip") return 4;
    if (s == "port") return 5;
    if (s == "snap") return 6;
    if (s == "text") return 7;
    if (s == "sim") return 8;
    if (s == "print") return 9;
    return 9;
}

bool build_enclosure(Document& doc, const std::string& stage, const std::string& board_step_path,
                     EnclosureResult* out, std::string* err) {
    EnclosureResult local;
    EnclosureResult& r = out ? *out : local;
    r = {};
    r.stage = stage.empty() ? "print" : stage;
    const int want = stage_rank(r.stage);
    auto fail = [&](const std::string& code, const std::string& msg) {
        r.ok = false;
        r.code = code;
        r.message = msg;
        if (err) *err = msg;
        return false;
    };

    if (want >= 1 && named_body(doc, "board").is_null()) {
        std::string werr;
        if (!write_board_step(board_step_path, &werr)) return fail("import.failed", werr);
        Feature imp;
        imp.type = FeatureType::ImportStep;
        imp.name = "Board";
        imp.params = {{"path", board_step_path}, {"index", 0}, {"scale", 1.0}};
        const EntityId fid = doc.graph().add(std::move(imp));
        std::string regen;
        if (!doc.graph().regenerate(doc, &regen)) return fail("import.failed", regen);
        const Feature* f = doc.graph().feature(fid);
        if (!f) return fail("import.failed", "import missing");
        doc.rename_body(f->output_body, "board");
    }
    r.board = named_body(doc, "board");

    if (want >= 2 && named_body(doc, "enclosure").is_null() && named_body(doc, "base").is_null()) {
        Feature box;
        box.type = FeatureType::Primitive;
        box.name = "Enclosure";
        box.params = {{"kind", "box"},
                      {"a", kEncW},
                      {"b", kEncD},
                      {"c", kEncH},
                      {"origin", {kEncOx, kEncOy, kEncOz}}};
        const EntityId bf = doc.graph().add(std::move(box));
        std::string regen;
        if (!doc.graph().regenerate(doc, &regen)) return fail("shell.failed", regen);
        const Feature* pf = doc.graph().feature(bf);
        const EntityId body = pf ? pf->output_body : EntityId{};
        doc.rename_body(body, "enclosure");
        Feature sh;
        sh.type = FeatureType::Shell;
        sh.params = {{"target", bf.str()},
                     {"faces", top_faces(doc, *doc.body(body))},
                     {"thickness", kWallMm}};
        doc.graph().add(std::move(sh));
        if (!doc.graph().regenerate(doc, &regen)) return fail("shell.failed", regen);
    }
    r.enclosure = named_body(doc, "enclosure");
    if (r.enclosure.is_null()) r.enclosure = named_body(doc, "base");

    if (want >= 3 && named_body(doc, "base").is_null()) {
        SplitRequest sr;
        sr.target = r.enclosure;
        sr.plane_point = {kEncOx + 0.5 * kEncW, kEncOy + 0.5 * kEncD, kSplitZ};
        sr.plane_normal = {0, 0, 1};
        sr.keep = "both";
        SplitResult split;
        if (!insert_split_body(doc, sr, &split))
            return fail(split.code.empty() ? "split.failed" : split.code, split.message);
        if (split.piece_ids.size() >= 2) {
            auto b0 = body_box(doc, split.piece_ids[0]);
            auto b1 = body_box(doc, split.piece_ids[1]);
            EntityId lo = split.piece_ids[0], hi = split.piece_ids[1];
            if (b0.max[2] > b1.max[2]) std::swap(lo, hi);
            doc.rename_body(lo, "base");
            doc.rename_body(hi, "lid");
            r.base = lo;
            r.lid = hi;
        }
    }
    r.base = named_body(doc, "base");
    r.lid = named_body(doc, "lid");

    if (want >= 4 && r.lip.is_null()) {
        bool has_lip = false;
        for (const auto& f : doc.graph().timeline()) {
            if (f.type == FeatureType::InContext && f.params.value("kind", "") == "lip") {
                has_lip = true;
                r.lip = f.output_body;
            }
        }
        if (!has_lip) {
            InContextLipRequest lip;
            lip.source_body = r.base;
            lip.fit = "slide";
            lip.mode = "live";
            InContextLipResult lr;
            if (!insert_in_context_lip(doc, lip, &lr))
                return fail(lr.code.empty() ? "in_context.failed" : lr.code, lr.message);
            r.lip = lr.body;
            r.lip_gap_mm = lr.measured_mm;
            r.lip_clearance_mm = lr.clearance_mm;
            if (!lr.body.is_null()) doc.rename_body(lr.body, "lip");
        }
    }
    if (r.lip.is_null()) r.lip = named_body(doc, "lip");
    if (!r.lip.is_null() && !r.base.is_null()) {
        auto st = in_context_status(doc, [&] {
            for (const auto& f : doc.graph().timeline()) {
                if (f.type == FeatureType::InContext && f.params.value("kind", "") == "lip")
                    return f.id;
            }
            return EntityId{};
        }());
        r.lip_gap_mm = st.measured_mm;
        r.lip_clearance_mm = st.clearance_mm;
    }

    if (want >= 5) {
        bool has_port = false;
        for (const auto& f : doc.graph().timeline()) {
            if (f.name == "Port cut") has_port = true;
        }
        if (!has_port && !r.board.is_null() && !r.base.is_null()) {
            ProjectCutRequest pc;
            pc.source = r.board;
            pc.target = r.base;
            pc.fit = "slide";
            ProjectCutResult pr;
            if (!insert_project_cut(doc, pc, &pr))
                return fail(pr.code.empty() ? "project.failed" : pr.code, pr.message);
        }
    }

    if (want >= 6 && named_body(doc, "snap_tab").is_null()) {
        SnapTabRequest st;
        st.origin = {kEncOx + 8.0, kEncOy + kEncD - 8.0, kEncOz + kWallMm};
        st.x_dir = {0, -1, 0};
        st.z_dir = {0, 0, 1};
        SnapTabResult sr;
        if (!insert_snap_tab(doc, st, &sr))
            return fail(sr.code.empty() ? "snap_tab.failed" : sr.code, sr.message);
        r.snap = sr.body;
        if (!sr.body.is_null()) doc.rename_body(sr.body, "snap_tab");
    }
    r.snap = named_body(doc, "snap_tab");

    if (want >= 7) {
        bool has_text = false;
        for (const auto& f : doc.graph().timeline()) {
            if (f.type == FeatureType::Text) {
                has_text = true;
                r.text = f.id;
                r.min_stroke_mm = f.params.value("min_stroke_mm", 0.0);
                r.nozzle_mm = f.params.value("nozzle_mm", 0.4);
                r.printable_stroke = f.params.value("printable_stroke", true);
            }
        }
        if (!has_text && !r.lid.is_null()) {
            auto box = body_box(doc, r.lid);
            TextRequest tr;
            tr.text = "SX-14";
            tr.mode = "raise";
            tr.target = r.lid;
            tr.height_mm = 6.0;
            tr.depth_mm = 0.8;
            tr.stroke_mm = 0.8;
            tr.origin = {box.min[0] + 8.0, box.min[1] + 8.0, box.max[2] - 0.05};
            tr.x_dir = {1, 0, 0};
            tr.y_dir = {0, 1, 0};
            TextResult tx;
            if (!insert_text_feature(doc, tr, &tx))
                return fail(tx.code.empty() ? "text.failed" : tx.code, tx.message);
            r.text = tx.feature;
            r.min_stroke_mm = tx.min_stroke_mm;
            r.nozzle_mm = tx.nozzle_mm;
            r.printable_stroke = tx.printable_stroke;
        }
    }

    if (want >= 8) {
        const double L = 16.0, W = 6.0, T = 1.5, hook = 0.5;
        auto mat = materials::find("PLA");
        const double e = (mat && mat->youngs_modulus_mpa > 0) ? mat->youngs_modulus_mpa : 3500.0;
        const double yield = (mat && mat->yield_strength_mpa > 0) ? mat->yield_strength_mpa : 60.0;
        const double i = fea::rect_inertia(W, T);
        const double force = 3.0 * e * i * hook / (L * L * L);
        auto q = sim::cantilever_check(force, L, e, W, T, mat && mat->poissons_ratio > 0
                                                              ? mat->poissons_ratio
                                                              : 0.3);
        r.cantilever_force_n = force;
        r.cantilever_defl_mm = q.extra.value("deflection_total_mm", q.value);
        r.cantilever_stress_mpa = q.extra.value("root_stress_mpa", 0.0);
        r.cantilever_strain = q.extra.value("snap_strain", 0.0);
        r.safety_factor =
            r.cantilever_stress_mpa > 1e-9 ? yield / r.cantilever_stress_mpa : 99.0;
        if (r.safety_factor < 1.0) return fail("sim.strain", "cantilever strain exceeds allowable");
    }

    r.ok = true;
    r.board = named_body(doc, "board");
    r.base = named_body(doc, "base");
    r.lid = named_body(doc, "lid");
    r.lip = named_body(doc, "lip");
    r.snap = named_body(doc, "snap_tab");
    r.enclosure = r.base;
    for (const auto& id : {r.board, r.base, r.lid, r.lip, r.snap}) {
        if (!id.is_null()) r.ids.push_back(id);
    }
    return true;
}

nlohmann::json enclosure_result_json(const EnclosureResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["stage"] = r.stage;
    j["board"] = r.board.is_null() ? "" : r.board.str();
    j["enclosure"] = r.enclosure.is_null() ? "" : r.enclosure.str();
    j["base"] = r.base.is_null() ? "" : r.base.str();
    j["lid"] = r.lid.is_null() ? "" : r.lid.str();
    j["lip"] = r.lip.is_null() ? "" : r.lip.str();
    j["snap"] = r.snap.is_null() ? "" : r.snap.str();
    j["text"] = r.text.is_null() ? "" : r.text.str();
    j["lip_gap_mm"] = r.lip_gap_mm;
    j["lip_clearance_mm"] = r.lip_clearance_mm;
    j["min_stroke_mm"] = r.min_stroke_mm;
    j["nozzle_mm"] = r.nozzle_mm;
    j["printable_stroke"] = r.printable_stroke;
    j["cantilever_force_n"] = r.cantilever_force_n;
    j["cantilever_defl_mm"] = r.cantilever_defl_mm;
    j["cantilever_stress_mpa"] = r.cantilever_stress_mpa;
    j["cantilever_strain"] = r.cantilever_strain;
    j["safety_factor"] = r.safety_factor;
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : r.ids) ids.push_back(id.str());
    j["ids"] = ids;
    return j;
}

}  // namespace sx
