#include "sx/interop.hpp"

#include "sx/document.hpp"
#include "sx/instances.hpp"
#include "sx/materials.hpp"
#include "sx/print.hpp"
#include "sx/shape_utils.hpp"
#include "sx/tessellate.hpp"

#include <miniz.h>

#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRep_Builder.hxx>
#include <ShapeFix_Shape.hxx>
#include <ShapeFix_Solid.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS_Shell.hxx>
#include <TopoDS_Solid.hxx>
#if !defined(SX_WASM_SLIM)
#include <IFSelect_ReturnStatus.hxx>
#include <IGESControl_Reader.hxx>
#include <IGESControl_Writer.hxx>
#include <Interface_Static.hxx>
#include <STEPControl_Reader.hxx>
#include <STEPControl_Writer.hxx>
#include <StlAPI_Reader.hxx>
#include <StlAPI_Writer.hxx>
#endif
#include <TopExp.hxx>
#include "sx/occt_types.hpp"
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopoDS_Shape.hxx>

#include <Standard_Failure.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <exception>
#include <fstream>
#include <iomanip>
#include <map>
#include <sstream>
#include <unordered_set>
#include <utility>

namespace sx::interop {
namespace {

void set_err(std::string* err, const std::string& msg) {
    if (err) *err = msg;
}

// One body per solid when the root contains solids; otherwise the root itself
// (shells/surfaces from IGES, mesh compounds from STL, etc.).
void collect_units(const TopoDS_Shape& root, std::vector<TopoDS_Shape>& out) {
    if (root.IsNull()) return;
    sx::occt::ShapeIndexedMap solids;
    TopExp::MapShapes(root, TopAbs_SOLID, solids);
    if (solids.Extent() > 0) {
        for (int i = 1; i <= solids.Extent(); ++i) out.push_back(solids(i));
    } else {
        out.push_back(root);
    }
}

std::vector<EntityId> add_units(Document& doc,
                                const std::vector<TopoDS_Shape>& units,
                                const std::string& name_prefix,
                                std::string* err) {
    if (units.empty()) {
        set_err(err, "no shapes to import");
        return {};
    }
    std::vector<EntityId> ids;
    ids.reserve(units.size());
    for (size_t i = 0; i < units.size(); ++i) {
        std::ostringstream name;
        name << name_prefix << (i + 1);
        ids.push_back(doc.add_body(units[i], name.str()));
    }
    return ids;
}

TopoDS_Shape make_compound(const Document& doc) {
    TopoDS_Compound compound;
    BRep_Builder builder;
    builder.MakeCompound(compound);
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        builder.Add(compound, b->shape);
    }
    return compound;
}

}  // namespace

#if defined(SX_WASM_SLIM)
bool export_step(const Document&, const std::string&, std::string* err) {
    set_err(err, "STEP export is not available in the slim customizer");
    return false;
}
std::vector<EntityId> import_step(Document&, const std::string&, std::string* err) {
    set_err(err, "STEP import is not available in the slim customizer");
    return {};
}
bool export_iges(const Document&, const std::string&, std::string* err) {
    set_err(err, "IGES export is not available in the slim customizer");
    return false;
}
std::vector<EntityId> import_iges(Document&, const std::string&, std::string* err) {
    set_err(err, "IGES import is not available in the slim customizer");
    return {};
}
std::vector<EntityId> import_stl(Document&, const std::string&, std::string* err) {
    set_err(err, "STL import is not available in the slim customizer");
    return {};
}
#else
bool export_step(const Document& doc, const std::string& path, std::string* err) {
    try {
        auto ids = doc.body_ids();
        if (ids.empty()) {
            set_err(err, "document has no bodies");
            return false;
        }
        Interface_Static::SetCVal("write.step.schema", "AP214");
        STEPControl_Writer writer;
        for (const auto& id : ids) {
            const Body* b = doc.body(id);
            if (!b || b->shape.IsNull()) continue;
            IFSelect_ReturnStatus st = writer.Transfer(b->shape, STEPControl_AsIs);
            if (st != IFSelect_RetDone) {
                set_err(err, "STEP transfer failed for body " + b->name);
                return false;
            }
        }
        IFSelect_ReturnStatus st = writer.Write(path.c_str());
        if (st != IFSelect_RetDone) {
            set_err(err, "cannot write STEP file " + path);
            return false;
        }
        return true;
    } catch (const Standard_Failure& e) {
        set_err(err, std::string("STEP export: ") + e.GetMessageString());
        return false;
    } catch (const std::exception& e) {
        set_err(err, std::string("STEP export: ") + e.what());
        return false;
    }
}

std::vector<EntityId> import_step(Document& doc, const std::string& path, std::string* err) {
    try {
        STEPControl_Reader reader;
        IFSelect_ReturnStatus st = reader.ReadFile(path.c_str());
        if (st != IFSelect_RetDone) {
            set_err(err, "cannot read STEP file " + path);
            return {};
        }
        reader.TransferRoots();
        const int n = reader.NbShapes();
        if (n <= 0) {
            set_err(err, "STEP file contains no shapes: " + path);
            return {};
        }
        std::vector<TopoDS_Shape> units;
        for (int i = 1; i <= n; ++i) collect_units(reader.Shape(i), units);
        return add_units(doc, units, "Imported ", err);
    } catch (const Standard_Failure& e) {
        set_err(err, std::string("STEP import: ") + e.GetMessageString());
        return {};
    } catch (const std::exception& e) {
        set_err(err, std::string("STEP import: ") + e.what());
        return {};
    }
}

bool export_iges(const Document& doc, const std::string& path, std::string* err) {
    try {
        auto ids = doc.body_ids();
        if (ids.empty()) {
            set_err(err, "document has no bodies");
            return false;
        }
        // BRep mode (1) preserves solid topology better than Face mode.
        IGESControl_Writer writer("MM", 1);
        for (const auto& id : ids) {
            const Body* b = doc.body(id);
            if (!b || b->shape.IsNull()) continue;
            if (!writer.AddShape(b->shape)) {
                set_err(err, "IGES transfer failed for body " + b->name);
                return false;
            }
        }
        writer.ComputeModel();
        if (!writer.Write(path.c_str())) {
            set_err(err, "cannot write IGES file " + path);
            return false;
        }
        return true;
    } catch (const Standard_Failure& e) {
        set_err(err, std::string("IGES export: ") + e.GetMessageString());
        return false;
    } catch (const std::exception& e) {
        set_err(err, std::string("IGES export: ") + e.what());
        return false;
    }
}

std::vector<EntityId> import_iges(Document& doc, const std::string& path, std::string* err) {
    try {
        IGESControl_Reader reader;
        IFSelect_ReturnStatus st = reader.ReadFile(path.c_str());
        if (st != IFSelect_RetDone) {
            set_err(err, "cannot read IGES file " + path);
            return {};
        }
        reader.TransferRoots();
        const int n = reader.NbShapes();
        if (n <= 0) {
            set_err(err, "IGES file contains no shapes: " + path);
            return {};
        }
        std::vector<TopoDS_Shape> units;
        for (int i = 1; i <= n; ++i) collect_units(reader.Shape(i), units);
        return add_units(doc, units, "Imported ", err);
    } catch (const Standard_Failure& e) {
        set_err(err, std::string("IGES import: ") + e.GetMessageString());
        return {};
    } catch (const std::exception& e) {
        set_err(err, std::string("IGES import: ") + e.what());
        return {};
    }
}
#endif

namespace {

PrintTriMesh collect_print_mesh(const Document& doc) {
    PrintTriMesh m;
    const PrintSetup& ps = doc.print_setup();
    const double lin = ps.mesh_linear > 0.0 ? ps.mesh_linear : 0.01;
    const double ang = ps.mesh_angular > 0.0 ? ps.mesh_angular : 0.1;
    for (const auto& id : doc.body_ids()) {
        const Body* body = doc.body(id);
        if (!body || body->shape.IsNull()) continue;
        if (shape::count(body->shape).solids < 1) continue;
        PrintTriMesh bm = tessellate_print(doc, id, lin, ang);
        const uint32_t base = static_cast<uint32_t>(m.positions.size() / 3);
        m.positions.insert(m.positions.end(), bm.positions.begin(), bm.positions.end());
        for (uint32_t idx : bm.indices) m.indices.push_back(base + idx);
    }
    return m;
}

PrintTriMesh collect_print_mesh_for_body(const Document& doc, const EntityId& body) {
    const PrintSetup& ps = doc.print_setup();
    const double lin = ps.mesh_linear > 0.0 ? ps.mesh_linear : 0.01;
    const double ang = ps.mesh_angular > 0.0 ? ps.mesh_angular : 0.1;
    return tessellate_print(doc, body, lin, ang);
}

void append_ascii_num(std::ostream& out, double v) {
    // snprintf + write: headed lavapipe/LLVM corrupts iostream num_put
    // (`_M_insert<double>` / codecvt) during 3MF export.
    char buf[64];
    const int n = std::snprintf(buf, sizeof(buf), "%.17g", v);
    if (n > 0)
        out.write(buf, static_cast<std::streamsize>(std::min(n, static_cast<int>(sizeof(buf) - 1))));
}

void append_ascii_u32(std::ostream& out, unsigned v) {
    char buf[16];
    const int n = std::snprintf(buf, sizeof(buf), "%u", v);
    if (n > 0)
        out.write(buf, static_cast<std::streamsize>(std::min(n, static_cast<int>(sizeof(buf) - 1))));
}

bool write_stl_from_mesh(const PrintTriMesh& mesh, const std::string& path, bool binary,
                         std::string* err) {
    if (mesh.indices.size() < 3) {
        set_err(err, "no tessellated triangles to export");
        return false;
    }
    auto tri_normal = [&](size_t t, double& nx, double& ny, double& nz) {
        const uint32_t i0 = mesh.indices[t], i1 = mesh.indices[t + 1], i2 = mesh.indices[t + 2];
        const double ax = mesh.positions[i1 * 3] - mesh.positions[i0 * 3];
        const double ay = mesh.positions[i1 * 3 + 1] - mesh.positions[i0 * 3 + 1];
        const double az = mesh.positions[i1 * 3 + 2] - mesh.positions[i0 * 3 + 2];
        const double bx = mesh.positions[i2 * 3] - mesh.positions[i0 * 3];
        const double by = mesh.positions[i2 * 3 + 1] - mesh.positions[i0 * 3 + 1];
        const double bz = mesh.positions[i2 * 3 + 2] - mesh.positions[i0 * 3 + 2];
        nx = ay * bz - az * by;
        ny = az * bx - ax * bz;
        nz = ax * by - ay * bx;
        const double len = std::sqrt(nx * nx + ny * ny + nz * nz);
        if (len > 1e-30) {
            nx /= len;
            ny /= len;
            nz /= len;
        } else {
            nx = 0;
            ny = 0;
            nz = 1;
        }
    };
    if (binary) {
        std::ofstream out(path, std::ios::binary);
        if (!out) {
            set_err(err, "cannot write STL file " + path);
            return false;
        }
        char header[80]{};
        std::memcpy(header, "SolidExpress", 12);
        out.write(header, 80);
        const uint32_t ntri = static_cast<uint32_t>(mesh.indices.size() / 3);
        out.write(reinterpret_cast<const char*>(&ntri), 4);
        for (size_t t = 0; t + 2 < mesh.indices.size(); t += 3) {
            double nx, ny, nz;
            tri_normal(t, nx, ny, nz);
            float rec[12] = {static_cast<float>(nx), static_cast<float>(ny), static_cast<float>(nz),
                             0, 0, 0, 0, 0, 0, 0, 0, 0};
            for (int k = 0; k < 3; ++k) {
                const uint32_t idx = mesh.indices[t + static_cast<size_t>(k)];
                rec[3 + k * 3] = static_cast<float>(mesh.positions[idx * 3]);
                rec[4 + k * 3] = static_cast<float>(mesh.positions[idx * 3 + 1]);
                rec[5 + k * 3] = static_cast<float>(mesh.positions[idx * 3 + 2]);
            }
            out.write(reinterpret_cast<const char*>(rec), 48);
            uint16_t attr = 0;
            out.write(reinterpret_cast<const char*>(&attr), 2);
        }
        return static_cast<bool>(out);
    }
    std::ofstream out(path);
    if (!out) {
        set_err(err, "cannot write STL file " + path);
        return false;
    }
    out << std::setprecision(17);
    out << "solid SolidExpress\n";
    for (size_t t = 0; t + 2 < mesh.indices.size(); t += 3) {
        double nx, ny, nz;
        tri_normal(t, nx, ny, nz);
        out << "  facet normal ";
        append_ascii_num(out, nx);
        out << ' ';
        append_ascii_num(out, ny);
        out << ' ';
        append_ascii_num(out, nz);
        out << "\n    outer loop\n";
        for (int k = 0; k < 3; ++k) {
            const uint32_t idx = mesh.indices[t + static_cast<size_t>(k)];
            out << "      vertex ";
            append_ascii_num(out, mesh.positions[idx * 3]);
            out << ' ';
            append_ascii_num(out, mesh.positions[idx * 3 + 1]);
            out << ' ';
            append_ascii_num(out, mesh.positions[idx * 3 + 2]);
            out << '\n';
        }
        out << "    endloop\n  endfacet\n";
    }
    out << "endsolid SolidExpress\n";
    return static_cast<bool>(out);
}

}  // namespace

bool export_stl(const Document& doc, const std::string& path, bool binary, std::string* err) {
    try {
        auto ids = doc.body_ids();
        if (ids.empty()) {
            set_err(err, "document has no bodies");
            return false;
        }
        PrintTriMesh mesh = collect_print_mesh(doc);
        if (!write_stl_from_mesh(mesh, path, binary, err)) return false;
        if (err) err->clear();
        return true;
    } catch (const Standard_Failure& e) {
        set_err(err, std::string("STL export: ") + e.GetMessageString());
        return false;
    } catch (const std::exception& e) {
        set_err(err, std::string("STL export: ") + e.what());
        return false;
    }
}

#if !defined(SX_WASM_SLIM)
std::vector<EntityId> import_stl(Document& doc, const std::string& path, std::string* err) {
    try {
        TopoDS_Shape shape;
        StlAPI_Reader reader;
        if (!reader.Read(shape, path.c_str()) || shape.IsNull()) {
            set_err(err, "cannot read STL file " + path);
            return {};
        }
        return {doc.add_body(shape, "Mesh 1")};
    } catch (const Standard_Failure& e) {
        set_err(err, std::string("STL import: ") + e.GetMessageString());
        return {};
    } catch (const std::exception& e) {
        set_err(err, std::string("STL import: ") + e.what());
        return {};
    }
}
#endif

TopoDS_Shape heal_shape(const TopoDS_Shape& shape, std::string* report) {
    if (shape.IsNull()) {
        if (report) *report = "heal: empty shape";
        return shape;
    }
    const auto before = shape::count(shape);
    TopoDS_Shape work = shape;
    try {
        BRepBuilderAPI_Sewing sew(1.0e-3);
        sew.Add(shape);
        sew.Perform();
        if (!sew.SewedShape().IsNull()) work = sew.SewedShape();
        Handle(ShapeFix_Shape) fix = new ShapeFix_Shape(work);
        fix->Perform();
        if (!fix->Shape().IsNull()) work = fix->Shape();
        if (shape::count(work).solids < 1) {
            for (TopExp_Explorer ex(work, TopAbs_SHELL); ex.More(); ex.Next()) {
                ShapeFix_Solid solid_fix;
                TopoDS_Solid made = solid_fix.SolidFromShell(TopoDS::Shell(ex.Current()));
                if (!made.IsNull() && shape::count(made).solids >= 1) {
                    work = made;
                    break;
                }
            }
        }
    } catch (const Standard_Failure& e) {
        if (report) *report = std::string("heal: ShapeFix failed (") + e.GetMessageString() + ")";
        return shape;
    }
    const auto after = shape::count(work);
    if (before.solids >= 1 && after.solids < 1) {
        if (report) *report = "heal: kept original (sewing dropped solids)";
        return shape;
    }
    BRepCheck_Analyzer chk(work);
    const bool valid = chk.IsValid();
    std::ostringstream ss;
    ss << "heal: faces " << before.faces << "→" << after.faces << ", solids "
       << before.solids << "→" << after.solids << (valid ? ", valid" : ", still open");
    if (report) *report = ss.str();
    return work;
}

namespace {

using TriMesh = PrintTriMesh;

void append_transformed(TriMesh& dest, const PrintTriMesh& src, const gp_Trsf& trsf) {
    const uint32_t base = static_cast<uint32_t>(dest.positions.size() / 3);
    for (size_t i = 0; i + 2 < src.positions.size(); i += 3) {
        gp_Pnt p(src.positions[i], src.positions[i + 1], src.positions[i + 2]);
        p.Transform(trsf);
        dest.positions.push_back(p.X());
        dest.positions.push_back(p.Y());
        dest.positions.push_back(p.Z());
    }
    for (uint32_t idx : src.indices) dest.indices.push_back(base + idx);
}

// Visible geometry for File → Export 3MF. Documents with instances tessellate
// each instance's source under its gp_Trsf and skip those source bodies
// (the UI already hides insert sources). Parts with zero instances keep
// body-at-identity, which is rungs 1–7.
TriMesh collect_mesh(const Document& doc) {
    const PrintSetup& ps = doc.print_setup();
    const double lin = ps.mesh_linear > 0.0 ? ps.mesh_linear : 0.01;
    const double ang = ps.mesh_angular > 0.0 ? ps.mesh_angular : 0.1;
    TriMesh m;
    if (doc.instances().empty()) {
        for (const auto& id : doc.body_ids()) {
            append_transformed(m, tessellate_print(doc, id, lin, ang), gp_Trsf());
        }
        return m;
    }
    std::unordered_set<EntityId> sources;
    sources.reserve(doc.instances().size());
    for (const auto& inst : doc.instances()) sources.insert(inst.source_body);
    std::map<EntityId, PrintTriMesh> cache;
    for (const auto& inst : doc.instances()) {
        auto it = cache.find(inst.source_body);
        if (it == cache.end()) {
            it = cache
                     .emplace(inst.source_body,
                              tessellate_print(doc, inst.source_body, lin, ang))
                     .first;
        }
        append_transformed(m, it->second, transform_of(inst));
    }
    for (const auto& id : doc.body_ids()) {
        if (sources.count(id)) continue;
        append_transformed(m, tessellate_print(doc, id, lin, ang), gp_Trsf());
    }
    return m;
}

TriMesh collect_mesh_for_body(const Document& doc, const EntityId& body) {
    const PrintSetup& ps = doc.print_setup();
    const double lin = ps.mesh_linear > 0.0 ? ps.mesh_linear : 0.01;
    const double ang = ps.mesh_angular > 0.0 ? ps.mesh_angular : 0.1;
    return tessellate_print(doc, body, lin, ang);
}

std::string xml_escape(const std::string& s) {
    std::string o;
    o.reserve(s.size());
    for (char c : s) {
        switch (c) {
            case '&':
                o += "&amp;";
                break;
            case '<':
                o += "&lt;";
                break;
            case '>':
                o += "&gt;";
                break;
            case '"':
                o += "&quot;";
                break;
            default:
                o += c;
        }
    }
    return o;
}

std::string color_hex(const std::array<float, 3>& c) {
    auto ch = [](float v) {
        int n = static_cast<int>(std::lround(std::clamp(v, 0.f, 1.f) * 255.f));
        return n;
    };
    char buf[16];
    std::snprintf(buf, sizeof(buf), "#%02X%02X%02XFF", ch(c[0]), ch(c[1]), ch(c[2]));
    return buf;
}

std::string trsf_attr(const gp_Trsf& t) {
    std::ostringstream ss;
    for (int r = 1; r <= 3; ++r) {
        for (int c = 1; c <= 4; ++c) {
            if (r > 1 || c > 1) ss << ' ';
            append_ascii_num(ss, t.Value(r, c));
        }
    }
    return ss.str();
}

struct MfObject {
    std::string name;
    EntityId body;
    EntityId instance;
    std::string material;
    std::array<float, 3> color{0.66f, 0.67f, 0.70f};
    TriMesh mesh;
    gp_Trsf trsf;
};

std::string resolved_material(const Document& doc, const EntityId& body, const std::string& inst_mat) {
    if (!inst_mat.empty()) return inst_mat;
    const Body* b = doc.body(body);
    return b ? b->material : "Unspecified";
}

std::vector<MfObject> collect_mf_objects(const Document& doc) {
    const PrintSetup& ps = doc.print_setup();
    const double lin = ps.mesh_linear > 0.0 ? ps.mesh_linear : 0.01;
    const double ang = ps.mesh_angular > 0.0 ? ps.mesh_angular : 0.1;
    const gp_Trsf print_t = print_rotation_trsf(ps);
    std::vector<MfObject> out;
    if (doc.instances().empty()) {
        for (const auto& id : doc.body_ids()) {
            const Body* b = doc.body(id);
            if (!b || b->shape.IsNull()) continue;
            MfObject o;
            o.name = b->name;
            o.body = id;
            o.material = b->material;
            o.color = b->color;
            o.mesh = tessellate_print(doc, id, lin, ang);
            o.trsf = print_t;
            out.push_back(std::move(o));
        }
        return out;
    }
    std::unordered_set<EntityId> sources;
    for (const auto& inst : doc.instances()) sources.insert(inst.source_body);
    std::map<EntityId, PrintTriMesh> cache;
    for (const auto& inst : doc.instances()) {
        auto it = cache.find(inst.source_body);
        if (it == cache.end()) {
            it = cache.emplace(inst.source_body, tessellate_print(doc, inst.source_body, lin, ang))
                     .first;
        }
        const Body* b = doc.body(inst.source_body);
        MfObject o;
        o.name = inst.name.empty() && b ? b->name : inst.name;
        o.body = inst.source_body;
        o.instance = inst.id;
        o.material = resolved_material(doc, inst.source_body, inst.material);
        o.color = b ? b->color : o.color;
        o.mesh = it->second;
        o.trsf = print_t * transform_of(inst);
        out.push_back(std::move(o));
    }
    for (const auto& id : doc.body_ids()) {
        if (sources.count(id)) continue;
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        MfObject o;
        o.name = b->name;
        o.body = id;
        o.material = b->material;
        o.color = b->color;
        o.mesh = tessellate_print(doc, id, lin, ang);
        o.trsf = print_t;
        out.push_back(std::move(o));
    }
    return out;
}

std::string model_header(const PrintSetup& ps) {
    std::ostringstream model;
    model << "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
          << "<model unit=\"millimeter\" xml:lang=\"en-US\" "
          << "xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\" "
          << "xmlns:m=\"http://schemas.microsoft.com/3dmanufacturing/material/2015/02\" "
          << "xmlns:sx=\"https://solid.express/3mf/2026\">\n"
          << "  <metadata name=\"sx:bed\">";
    append_ascii_num(model, ps.bed_x);
    model << "x";
    append_ascii_num(model, ps.bed_y);
    model << "x";
    append_ascii_num(model, ps.bed_z);
    model << "</metadata>\n  <metadata name=\"sx:layer\">";
    append_ascii_num(model, ps.layer_height);
    model << "</metadata>\n  <metadata name=\"sx:min_wall\">";
    append_ascii_num(model, ps.min_wall);
    model << "</metadata>\n";
    return model.str();
}

std::string ctypes_xml() {
    return "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
           "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
           "<Default Extension=\"rels\" "
           "ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
           "<Default Extension=\"model\" "
           "ContentType=\"application/vnd.ms-package.3dmanufacturing-3dmodel+xml\"/>"
           "</Types>";
}

std::string rels_xml() {
    return "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
           "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
           "<Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" "
           "Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>"
           "</Relationships>";
}

bool write_3mf_zip_bytes(const std::string& xml, std::string* bytes, std::string* err) {
    mz_zip_archive zip{};
    if (!mz_zip_writer_init_heap(&zip, 0, xml.size() + 4096)) {
        set_err(err, "cannot create 3MF zip");
        return false;
    }
    auto add = [&](const char* name, const std::string& data) {
        return mz_zip_writer_add_mem(&zip, name, data.data(), data.size(), MZ_DEFAULT_COMPRESSION) ==
               MZ_TRUE;
    };
    bool ok = add("[Content_Types].xml", ctypes_xml()) && add("_rels/.rels", rels_xml()) &&
              add("3D/3dmodel.model", xml);
    void* p = nullptr;
    size_t n = 0;
    ok = ok && mz_zip_writer_finalize_heap_archive(&zip, &p, &n) == MZ_TRUE;
    if (ok && p && n > 0 && bytes) bytes->assign(static_cast<char*>(p), n);
    mz_free(p);
    mz_zip_writer_end(&zip);
    if (!ok) {
        set_err(err, "3MF zip write failed");
        return false;
    }
    if (err) err->clear();
    return true;
}

bool write_3mf_zip(const std::string& path, const std::string& xml, std::string* err) {
    std::string bytes;
    if (!write_3mf_zip_bytes(xml, &bytes, err)) return false;
    std::ofstream out(path, std::ios::binary);
    if (!out) {
        set_err(err, "cannot create " + path);
        return false;
    }
    out.write(bytes.data(), static_cast<std::streamsize>(bytes.size()));
    if (!out) {
        set_err(err, "3MF zip write failed");
        std::remove(path.c_str());
        return false;
    }
    if (err) err->clear();
    return true;
}

void write_mesh_xml(std::ostringstream& model, const TriMesh& mesh) {
    model << "      <mesh>\n        <vertices>\n";
    for (size_t i = 0; i + 2 < mesh.positions.size(); i += 3) {
        model << "          <vertex x=\"";
        append_ascii_num(model, mesh.positions[i]);
        model << "\" y=\"";
        append_ascii_num(model, mesh.positions[i + 1]);
        model << "\" z=\"";
        append_ascii_num(model, mesh.positions[i + 2]);
        model << "\"/>\n";
    }
    model << "        </vertices>\n        <triangles>\n";
    for (size_t i = 0; i + 2 < mesh.indices.size(); i += 3) {
        model << "          <triangle v1=\"";
        append_ascii_u32(model, mesh.indices[i]);
        model << "\" v2=\"";
        append_ascii_u32(model, mesh.indices[i + 1]);
        model << "\" v3=\"";
        append_ascii_u32(model, mesh.indices[i + 2]);
        model << "\"/>\n";
    }
    model << "        </triangles>\n      </mesh>\n";
}

std::string b64(const std::string& raw) {
    static const char* tbl =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string out;
    out.reserve(((raw.size() + 2) / 3) * 4);
    size_t i = 0;
    while (i + 2 < raw.size()) {
        unsigned n = (static_cast<unsigned char>(raw[i]) << 16) |
                     (static_cast<unsigned char>(raw[i + 1]) << 8) |
                     static_cast<unsigned char>(raw[i + 2]);
        out.push_back(tbl[(n >> 18) & 63]);
        out.push_back(tbl[(n >> 12) & 63]);
        out.push_back(tbl[(n >> 6) & 63]);
        out.push_back(tbl[n & 63]);
        i += 3;
    }
    if (i < raw.size()) {
        unsigned n = static_cast<unsigned char>(raw[i]) << 16;
        if (i + 1 < raw.size()) n |= static_cast<unsigned char>(raw[i + 1]) << 8;
        out.push_back(tbl[(n >> 18) & 63]);
        out.push_back(tbl[(n >> 12) & 63]);
        out.push_back(i + 1 < raw.size() ? tbl[(n >> 6) & 63] : '=');
        out.push_back('=');
    }
    return out;
}

// Weld like tools/check_rung01.py manifold_report: np.round(V, 6) then count
// undirected edges. A closed solid uses every edge exactly twice.
struct WeldKey {
    long long x = 0, y = 0, z = 0;
    bool operator<(const WeldKey& o) const {
        if (x != o.x) return x < o.x;
        if (y != o.y) return y < o.y;
        return z < o.z;
    }
};

long long weld_q(double v) { return std::llround(v * 1e6); }

template <typename Xform>
bool mesh_edges_closed(const TriMesh& mesh, Xform xform, std::string* err) {
    const size_t nvert = mesh.positions.size() / 3;
    std::map<WeldKey, uint32_t> weld;
    std::vector<uint32_t> remap(nvert);
    uint32_t next = 0;
    for (size_t i = 0; i < nvert; ++i) {
        const auto p = xform(mesh.positions[i * 3], mesh.positions[i * 3 + 1],
                             mesh.positions[i * 3 + 2]);
        WeldKey key{weld_q(p[0]), weld_q(p[1]), weld_q(p[2])};
        auto [it, inserted] = weld.emplace(key, next);
        if (inserted) ++next;
        remap[i] = it->second;
    }
    std::map<std::pair<uint32_t, uint32_t>, int> edges;
    for (size_t i = 0; i + 2 < mesh.indices.size(); i += 3) {
        const uint32_t ia = mesh.indices[i];
        const uint32_t ib = mesh.indices[i + 1];
        const uint32_t ic = mesh.indices[i + 2];
        if (ia >= nvert || ib >= nvert || ic >= nvert) continue;
        uint32_t a = remap[ia], b = remap[ib], c = remap[ic];
        if (a == b || b == c || a == c) continue;
        auto add = [&](uint32_t u, uint32_t v) {
            if (u > v) std::swap(u, v);
            edges[{u, v}] += 1;
        };
        add(a, b);
        add(b, c);
        add(c, a);
    }
    int bad = 0;
    for (const auto& e : edges) {
        if (e.second != 2) ++bad;
    }
    if (bad != 0) {
        set_err(err, "3MF mesh is open (" + std::to_string(bad) + "/" +
                         std::to_string(edges.size()) + " edges not shared twice)");
        return false;
    }
    return true;
}

}  // namespace

bool export_3mf(const Document& doc, const std::string& path, std::string* err) {
    try {
        auto objects = collect_mf_objects(doc);
        bool any = false;
        for (const auto& o : objects) {
            if (!o.mesh.indices.empty()) any = true;
        }
        if (!any) {
            set_err(err, "no tessellated triangles to export");
            return false;
        }
        const PrintSetup& ps = doc.print_setup();
        auto identity = [](double x, double y, double z) {
            return std::array<double, 3>{x, y, z};
        };
        if (doc.instances().empty()) {
            for (const auto& o : objects) {
                if (!mesh_edges_closed(o.mesh, identity, err)) {
                    std::remove(path.c_str());
                    return false;
                }
            }
        }
        std::vector<std::string> mat_names;
        auto mat_index = [&](const std::string& name) -> int {
            auto it = std::find(mat_names.begin(), mat_names.end(), name);
            if (it != mat_names.end())
                return static_cast<int>(std::distance(mat_names.begin(), it));
            mat_names.push_back(name);
            return static_cast<int>(mat_names.size() - 1);
        };
        for (const auto& o : objects) mat_index(o.material.empty() ? "Unspecified" : o.material);

        std::ostringstream model;
        model << std::setprecision(17);
        model << model_header(ps);
        model << "  <resources>\n";
        model << "    <basematerials id=\"1\">\n";
        for (const auto& name : mat_names) {
            std::array<float, 3> col{0.66f, 0.67f, 0.70f};
            if (auto m = materials::find(name)) {
                (void)m;
            }
            for (const auto& o : objects) {
                if ((o.material.empty() ? "Unspecified" : o.material) == name) {
                    col = o.color;
                    break;
                }
            }
            model << "      <base name=\"" << xml_escape(name) << "\" displaycolor=\""
                  << color_hex(col) << "\"/>\n";
        }
        model << "    </basematerials>\n";
        model << "    <m:colorgroup id=\"2\">\n";
        for (const auto& name : mat_names) {
            std::array<float, 3> col{0.66f, 0.67f, 0.70f};
            for (const auto& o : objects) {
                if ((o.material.empty() ? "Unspecified" : o.material) == name) {
                    col = o.color;
                    break;
                }
            }
            model << "      <m:color color=\"" << color_hex(col) << "\"/>\n";
        }
        model << "    </m:colorgroup>\n";
        int oid = 3;
        std::vector<int> object_ids;
        object_ids.reserve(objects.size());
        for (const auto& o : objects) {
            if (o.mesh.indices.empty()) {
                object_ids.push_back(-1);
                continue;
            }
            const int pi = mat_index(o.material.empty() ? "Unspecified" : o.material);
            model << "    <object id=\"" << oid << "\" type=\"model\" name=\""
                  << xml_escape(o.name) << "\" pid=\"1\" pindex=\"" << pi << "\">\n";
            write_mesh_xml(model, o.mesh);
            model << "    </object>\n";
            object_ids.push_back(oid);
            ++oid;
        }
        model << "  </resources>\n  <build>\n";
        for (size_t i = 0; i < objects.size(); ++i) {
            if (object_ids[i] < 0) continue;
            model << "    <item objectid=\"" << object_ids[i] << "\" transform=\""
                  << trsf_attr(objects[i].trsf) << "\"/>\n";
        }
        model << "  </build>\n</model>\n";
        if (path.empty()) {
            set_err(err, "empty 3MF path");
            return false;
        }
        return write_3mf_zip(path, model.str(), err);
    } catch (const std::exception& e) {
        set_err(err, std::string("3MF export: ") + e.what());
        return false;
    }
}

bool export_3mf_bytes(const Document& doc, std::string* bytes, std::string* err) {
    try {
        auto objects = collect_mf_objects(doc);
        bool any = false;
        for (const auto& o : objects) {
            if (!o.mesh.indices.empty()) any = true;
        }
        if (!any) {
            set_err(err, "no tessellated triangles to export");
            return false;
        }
        const PrintSetup& ps = doc.print_setup();
        auto identity = [](double x, double y, double z) {
            return std::array<double, 3>{x, y, z};
        };
        if (doc.instances().empty()) {
            for (const auto& o : objects) {
                if (!mesh_edges_closed(o.mesh, identity, err)) return false;
            }
        }
        std::vector<std::string> mat_names;
        auto mat_index = [&](const std::string& name) -> int {
            auto it = std::find(mat_names.begin(), mat_names.end(), name);
            if (it != mat_names.end())
                return static_cast<int>(std::distance(mat_names.begin(), it));
            mat_names.push_back(name);
            return static_cast<int>(mat_names.size() - 1);
        };
        for (const auto& o : objects) mat_index(o.material.empty() ? "Unspecified" : o.material);

        std::ostringstream model;
        model << std::setprecision(17);
        model << model_header(ps);
        model << "  <resources>\n";
        model << "    <basematerials id=\"1\">\n";
        for (const auto& name : mat_names) {
            std::array<float, 3> col{0.66f, 0.67f, 0.70f};
            for (const auto& o : objects) {
                if ((o.material.empty() ? "Unspecified" : o.material) == name) {
                    col = o.color;
                    break;
                }
            }
            model << "      <base name=\"" << xml_escape(name) << "\" displaycolor=\""
                  << color_hex(col) << "\"/>\n";
        }
        model << "    </basematerials>\n";
        model << "    <m:colorgroup id=\"2\">\n";
        for (const auto& name : mat_names) {
            std::array<float, 3> col{0.66f, 0.67f, 0.70f};
            for (const auto& o : objects) {
                if ((o.material.empty() ? "Unspecified" : o.material) == name) {
                    col = o.color;
                    break;
                }
            }
            model << "      <m:color color=\"" << color_hex(col) << "\"/>\n";
        }
        model << "    </m:colorgroup>\n";
        int oid = 3;
        std::vector<int> object_ids;
        object_ids.reserve(objects.size());
        for (const auto& o : objects) {
            if (o.mesh.indices.empty()) {
                object_ids.push_back(-1);
                continue;
            }
            const int pi = mat_index(o.material.empty() ? "Unspecified" : o.material);
            model << "    <object id=\"" << oid << "\" type=\"model\" name=\""
                  << xml_escape(o.name) << "\" pid=\"1\" pindex=\"" << pi << "\">\n";
            write_mesh_xml(model, o.mesh);
            model << "    </object>\n";
            object_ids.push_back(oid);
            ++oid;
        }
        model << "  </resources>\n  <build>\n";
        for (size_t i = 0; i < objects.size(); ++i) {
            if (object_ids[i] < 0) continue;
            model << "    <item objectid=\"" << object_ids[i] << "\" transform=\""
                  << trsf_attr(objects[i].trsf) << "\"/>\n";
        }
        model << "  </build>\n</model>\n";
        return write_3mf_zip_bytes(model.str(), bytes, err);
    } catch (const std::exception& e) {
        set_err(err, std::string("3MF export: ") + e.what());
        return false;
    }
}

bool export_3mf_for_body(const Document& doc, const EntityId& body, const std::string& path, std::string* err) {
    try {
        TriMesh mesh = collect_mesh_for_body(doc, body);
        if (mesh.indices.empty()) {
            set_err(err, "no tessellated triangles to export");
            return false;
        }
        const PrintSetup& ps = doc.print_setup();
        auto xform = [&](double x, double y, double z) {
            return std::array<double, 3>{
                ps.rot[0] * x + ps.rot[1] * y + ps.rot[2] * z,
                ps.rot[3] * x + ps.rot[4] * y + ps.rot[5] * z,
                ps.rot[6] * x + ps.rot[7] * y + ps.rot[8] * z};
        };
        if (!mesh_edges_closed(mesh, xform, err)) {
            std::remove(path.c_str());
            return false;
        }
        std::ostringstream model;
        model << "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
              << "<model unit=\"millimeter\" "
              << "xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\" "
              << "xmlns:m=\"http://schemas.microsoft.com/3dmanufacturing/material/2015/02\" "
              << "xmlns:sx=\"https://solid.express/3mf/2026\">\n"
              << "  <metadata name=\"sx:bed\">";
        append_ascii_num(model, ps.bed_x);
        model << "x";
        append_ascii_num(model, ps.bed_y);
        model << "x";
        append_ascii_num(model, ps.bed_z);
        model << "</metadata>\n  <metadata name=\"sx:layer\">";
        append_ascii_num(model, ps.layer_height);
        model << "</metadata>\n  <metadata name=\"sx:min_wall\">";
        append_ascii_num(model, ps.min_wall);
        model << "</metadata>\n"
              << "  <resources>\n    <object id=\"1\" type=\"model\">\n      <mesh>\n"
              << "        <vertices>\n";
        for (size_t i = 0; i + 2 < mesh.positions.size(); i += 3) {
            const auto p = xform(mesh.positions[i], mesh.positions[i + 1], mesh.positions[i + 2]);
            model << "          <vertex x=\"";
            append_ascii_num(model, p[0]);
            model << "\" y=\"";
            append_ascii_num(model, p[1]);
            model << "\" z=\"";
            append_ascii_num(model, p[2]);
            model << "\"/>\n";
        }
        model << "        </vertices>\n        <triangles>\n";
        for (size_t i = 0; i + 2 < mesh.indices.size(); i += 3) {
            model << "          <triangle v1=\"";
            append_ascii_u32(model, mesh.indices[i]);
            model << "\" v2=\"";
            append_ascii_u32(model, mesh.indices[i + 1]);
            model << "\" v3=\"";
            append_ascii_u32(model, mesh.indices[i + 2]);
            model << "\"/>\n";
        }
        model << "        </triangles>\n      </mesh>\n    </object>\n  </resources>\n"
              << "  <build><item objectid=\"1\"/></build>\n</model>\n";
        const std::string xml = model.str();
        const std::string ctypes =
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
            "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
            "<Default Extension=\"rels\" "
            "ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
            "<Default Extension=\"model\" "
            "ContentType=\"application/vnd.ms-package.3dmanufacturing-3dmodel+xml\"/>"
            "</Types>";
        const std::string rels =
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
            "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
            "<Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" "
            "Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>"
            "</Relationships>";
        (void)ctypes;
        (void)rels;
        return write_3mf_zip(path, xml, err);
    } catch (const std::exception& e) {
        set_err(err, std::string("3MF export: ") + e.what());
        return false;
    }
}

bool export_gltf(const Document& doc, const std::string& path, std::string* err) {
    try {
        TriMesh mesh = collect_mesh(doc);
        if (mesh.indices.empty()) {
            set_err(err, "no tessellated triangles to export");
            return false;
        }
        std::vector<float> fpos(mesh.positions.size());
        for (size_t i = 0; i < mesh.positions.size(); ++i)
            fpos[i] = static_cast<float>(mesh.positions[i]);
        std::string bin;
        bin.resize(fpos.size() * sizeof(float) + mesh.indices.size() * sizeof(uint32_t));
        std::memcpy(bin.data(), fpos.data(), fpos.size() * sizeof(float));
        std::memcpy(bin.data() + fpos.size() * sizeof(float), mesh.indices.data(),
                    mesh.indices.size() * sizeof(uint32_t));
        const size_t pos_bytes = fpos.size() * sizeof(float);
        const size_t idx_bytes = mesh.indices.size() * sizeof(uint32_t);
        float minx = fpos[0], miny = fpos[1], minz = fpos[2];
        float maxx = minx, maxy = miny, maxz = minz;
        for (size_t i = 0; i + 2 < fpos.size(); i += 3) {
            minx = std::min(minx, fpos[i]);
            miny = std::min(miny, fpos[i + 1]);
            minz = std::min(minz, fpos[i + 2]);
            maxx = std::max(maxx, fpos[i]);
            maxy = std::max(maxy, fpos[i + 1]);
            maxz = std::max(maxz, fpos[i + 2]);
        }
        const int nvert = static_cast<int>(mesh.positions.size() / 3);
        const int nidx = static_cast<int>(mesh.indices.size());
        std::ostringstream j;
        j << "{\n  \"asset\": {\"version\": \"2.0\", \"generator\": \"SolidExpress\"},\n"
          << "  \"scene\": 0,\n  \"scenes\": [{\"nodes\": [0]}],\n"
          << "  \"nodes\": [{\"mesh\": 0}],\n"
          << "  \"meshes\": [{\"primitives\": [{\"attributes\": {\"POSITION\": 0}, \"indices\": 1}]}],\n"
          << "  \"accessors\": [\n"
          << "    {\"bufferView\": 0, \"componentType\": 5126, \"count\": " << nvert
          << ", \"type\": \"VEC3\", \"min\": [" << minx << "," << miny << "," << minz
          << "], \"max\": [" << maxx << "," << maxy << "," << maxz << "]},\n"
          << "    {\"bufferView\": 1, \"componentType\": 5125, \"count\": " << nidx
          << ", \"type\": \"SCALAR\"}\n  ],\n"
          << "  \"bufferViews\": [\n"
          << "    {\"buffer\": 0, \"byteOffset\": 0, \"byteLength\": " << pos_bytes << "},\n"
          << "    {\"buffer\": 0, \"byteOffset\": " << pos_bytes << ", \"byteLength\": " << idx_bytes
          << "}\n  ],\n"
          << "  \"buffers\": [{\"byteLength\": " << bin.size()
          << ", \"uri\": \"data:application/octet-stream;base64," << b64(bin) << "\"}]\n}\n";
        std::ofstream out(path);
        if (!out) {
            set_err(err, "cannot write " + path);
            return false;
        }
        out << j.str();
        return true;
    } catch (const std::exception& e) {
        set_err(err, std::string("glTF export: ") + e.what());
        return false;
    }
}

}  // namespace sx::interop
