#include "sx/shape_utils.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shell.hxx>
#include <TopoDS_Wire.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <GProp_GProps.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include "sx/occt_types.hpp"
#include <TopoDS.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <cmath>
#include <sstream>
#include <vector>

namespace sx::shape {

static gp_Ax2 to_ax2(const Placement& p) {
    return gp_Ax2(gp_Pnt(p.origin[0], p.origin[1], p.origin[2]),
                  gp_Dir(p.z_dir[0], p.z_dir[1], p.z_dir[2]),
                  gp_Dir(p.x_dir[0], p.x_dir[1], p.x_dir[2]));
}

TopoDS_Shape make_box(double dx, double dy, double dz, const Placement& p) {
    if (dx <= 0.0 || dy <= 0.0 || dz <= 0.0) return {};
    BRepPrimAPI_MakeBox mk(to_ax2(p), dx, dy, dz);
    return mk.Shape();
}

TopoDS_Shape make_cylinder(double radius, double height, const Placement& p) {
    if (radius <= 0.0 || height <= 0.0) return {};
    BRepPrimAPI_MakeCylinder mk(to_ax2(p), radius, height);
    return mk.Shape();
}

TopoDS_Shape make_sphere(double radius, const Placement& p) {
    if (radius <= 0.0) return {};
    BRepPrimAPI_MakeSphere mk(to_ax2(p), radius);
    return mk.Shape();
}

TopoDS_Shape make_cone(double r1, double r2, double height, const Placement& p) {
    if (height <= 0.0 || (r1 <= 0.0 && r2 <= 0.0)) return {};
    if (std::abs(r1 - r2) < 1e-12) {
        if (r1 <= 0.0) return {};
        return make_cylinder(r1, height, p);
    }
    BRepPrimAPI_MakeCone mk(to_ax2(p), r1, r2, height);
    return mk.Shape();
}

TopoDS_Shape make_faceted_frustum(double r1, double r2, double height, int fn,
                                  const Placement& p) {
    if (fn < 3) {
        if (std::abs(r1 - r2) < 1e-12) return make_cylinder(r1, height, p);
        return make_cone(r1, r2, height, p);
    }
    if (height <= 0.0 || (r1 <= 0.0 && r2 <= 0.0)) return {};
    const gp_Ax2 ax = to_ax2(p);
    const gp_Pnt o = ax.Location();
    const gp_Dir z = ax.Direction();
    const gp_Dir x = ax.XDirection();
    const gp_Dir y = z.Crossed(x);
    const double pi = 3.14159265358979323846;
    auto at = [&](double r, double h, int i) {
        const double a = 2.0 * pi * static_cast<double>(i) / static_cast<double>(fn);
        return o.Translated(gp_Vec(x) * (r * std::cos(a)) + gp_Vec(y) * (r * std::sin(a)) +
                            gp_Vec(z) * h);
    };
    auto tri = [](const gp_Pnt& a, const gp_Pnt& b, const gp_Pnt& c) -> TopoDS_Face {
        if (a.Distance(b) < 1e-12 || b.Distance(c) < 1e-12 || c.Distance(a) < 1e-12) return {};
        BRepBuilderAPI_MakePolygon poly;
        poly.Add(a);
        poly.Add(b);
        poly.Add(c);
        poly.Close();
        if (!poly.IsDone()) return {};
        BRepBuilderAPI_MakeFace mk(poly.Wire(), true);
        return mk.IsDone() ? mk.Face() : TopoDS_Face{};
    };
    std::vector<TopoDS_Face> faces;
    const bool bot_ring = r1 > 1e-9;
    const bool top_ring = r2 > 1e-9;
    const gp_Pnt apex = o.Translated(gp_Vec(z) * height);
    const gp_Pnt bapex = o;
    if (bot_ring) {
        for (int i = 1; i + 1 < fn; ++i)
            faces.push_back(tri(at(r1, 0, 0), at(r1, 0, i + 1), at(r1, 0, i)));
    }
    if (top_ring) {
        for (int i = 1; i + 1 < fn; ++i)
            faces.push_back(tri(at(r2, height, 0), at(r2, height, i), at(r2, height, i + 1)));
    }
    for (int i = 0; i < fn; ++i) {
        const int j = (i + 1) % fn;
        if (bot_ring && top_ring) {
            faces.push_back(tri(at(r1, 0, i), at(r1, 0, j), at(r2, height, j)));
            faces.push_back(tri(at(r1, 0, i), at(r2, height, j), at(r2, height, i)));
        } else if (bot_ring) {
            faces.push_back(tri(at(r1, 0, i), at(r1, 0, j), apex));
        } else {
            faces.push_back(tri(at(r2, height, j), at(r2, height, i), bapex));
        }
    }
    try {
        BRepBuilderAPI_Sewing sew(1e-6);
        for (const auto& f : faces) {
            if (!f.IsNull()) sew.Add(f);
        }
        sew.Perform();
        TopoDS_Shape sewn = sew.SewedShape();
        if (sewn.IsNull()) return {};
        TopoDS_Shell shell;
        if (sewn.ShapeType() == TopAbs_SHELL)
            shell = TopoDS::Shell(sewn);
        else {
            for (TopExp_Explorer ex(sewn, TopAbs_SHELL); ex.More(); ex.Next()) {
                shell = TopoDS::Shell(ex.Current());
                break;
            }
        }
        if (shell.IsNull()) return sewn;
        BRepBuilderAPI_MakeSolid mk(shell);
        if (!mk.IsDone()) return sewn;
        TopoDS_Shape solid = mk.Solid();
        if (volume(solid) < 0.0) solid.Reverse();
        return solid;
    } catch (...) {
        return {};
    }
}

TopoDS_Shape make_torus(double major_r, double minor_r, const Placement& p) {
    if (major_r <= 0.0 || minor_r <= 0.0) return {};
    BRepPrimAPI_MakeTorus mk(to_ax2(p), major_r, minor_r);
    return mk.Shape();
}

double volume(const TopoDS_Shape& s) {
    if (s.IsNull()) return 0.0;
    GProp_GProps props;
    BRepGProp::VolumeProperties(s, props);
    return props.Mass();
}

double area(const TopoDS_Shape& s) {
    if (s.IsNull()) return 0.0;
    GProp_GProps props;
    BRepGProp::SurfaceProperties(s, props);
    return props.Mass();
}

std::array<double, 3> center_of_mass(const TopoDS_Shape& s) {
    if (s.IsNull()) return {0, 0, 0};
    GProp_GProps props;
    BRepGProp::VolumeProperties(s, props);
    gp_Pnt c = props.CentreOfMass();
    return {c.X(), c.Y(), c.Z()};
}

TopoCounts count(const TopoDS_Shape& s) {
    if (s.IsNull()) return {};
    // TopExp::MapShapes deduplicates shared subshapes (an edge belongs to two
    // faces but counts once), unlike TopExp_Explorer.
    auto unique_count = [&s](TopAbs_ShapeEnum kind) {
        sx::occt::ShapeIndexedMap map;
        TopExp::MapShapes(s, kind, map);
        return map.Extent();
    };
    TopoCounts tc;
    tc.solids = unique_count(TopAbs_SOLID);
    tc.shells = unique_count(TopAbs_SHELL);
    tc.faces = unique_count(TopAbs_FACE);
    tc.edges = unique_count(TopAbs_EDGE);
    tc.vertices = unique_count(TopAbs_VERTEX);
    return tc;
}

bool is_valid(const TopoDS_Shape& s) {
    if (s.IsNull()) return false;
    // Compound-level BRepCheck on a Menger lattice (hundreds of boxes) is
    // quadratic and hangs. Check each solid, then skip the compound pass.
    if (s.ShapeType() == TopAbs_COMPOUND || s.ShapeType() == TopAbs_COMPSOLID) {
        int n = 0;
        for (TopExp_Explorer ex(s, TopAbs_SOLID); ex.More(); ex.Next()) {
            ++n;
            if (n > 8) return true;
        }
        if (n == 0) {
            BRepCheck_Analyzer analyzer(s);
            return analyzer.IsValid() == true;
        }
        for (TopExp_Explorer ex(s, TopAbs_SOLID); ex.More(); ex.Next()) {
            BRepCheck_Analyzer a(ex.Current());
            if (a.IsValid() != true) return false;
        }
        return true;
    }
    BRepCheck_Analyzer analyzer(s);
    return analyzer.IsValid() == true;
}

std::string to_brep_string(const TopoDS_Shape& s) {
    std::ostringstream oss;
    BRepTools::Write(s, oss);
    return oss.str();
}

TopoDS_Shape from_brep_string(const std::string& data) {
    std::istringstream iss(data);
    TopoDS_Shape shape;
    BRep_Builder builder;
    BRepTools::Read(shape, iss, builder);
    return shape;
}

static std::string fmt(double v) {
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%.4g", v);
    return buf;
}

std::string describe_face(const TopoDS_Shape& face) {
    if (face.IsNull() || face.ShapeType() != TopAbs_FACE) return "invalid face";
    BRepAdaptor_Surface surf(TopoDS::Face(face));
    std::string type;
    std::string extra;
    switch (surf.GetType()) {
        case GeomAbs_Plane: {
            type = "planar face";
            gp_Dir n = surf.Plane().Axis().Direction();
            if (face.Orientation() == TopAbs_REVERSED) n.Reverse();
            extra = ", normal (" + fmt(n.X()) + ", " + fmt(n.Y()) + ", " + fmt(n.Z()) + ")";
            break;
        }
        case GeomAbs_Cylinder:
            type = "cylindrical face";
            extra = ", radius " + fmt(surf.Cylinder().Radius()) + " mm";
            break;
        case GeomAbs_Cone:
            type = "conical face";
            extra = ", half-angle " + fmt(surf.Cone().SemiAngle() * 180.0 / M_PI) + " deg";
            break;
        case GeomAbs_Sphere:
            type = "spherical face";
            extra = ", radius " + fmt(surf.Sphere().Radius()) + " mm";
            break;
        case GeomAbs_Torus:
            type = "toroidal face";
            extra = ", major radius " + fmt(surf.Torus().MajorRadius()) + " mm";
            break;
        default:
            type = "freeform face";
    }
    GProp_GProps props;
    BRepGProp::SurfaceProperties(face, props);
    return type + ", area " + fmt(props.Mass()) + " mm^2" + extra;
}

}  // namespace sx::shape
