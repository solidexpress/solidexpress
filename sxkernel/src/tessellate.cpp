#include "sx/tessellate.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRep_Tool.hxx>
#include <GCPnts_QuasiUniformDeflection.hxx>
#include <GeomAbs_CurveType.hxx>
#include <Poly_Polygon3D.hxx>
#include <Poly_PolygonOnTriangulation.hxx>
#include <Poly_Triangulation.hxx>
#include <TopExp.hxx>
#include <TopLoc_Location.hxx>
#include "sx/occt_types.hpp"
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>

#include <stdexcept>

#include "sx/document.hpp"

namespace sx {

namespace {

void append_xyz(std::vector<float>& pts, const gp_Pnt& p) {
    pts.push_back(static_cast<float>(p.X()));
    pts.push_back(static_cast<float>(p.Y()));
    pts.push_back(static_cast<float>(p.Z()));
}

// IncrementalMesh does not always write Polygon3D / PolygonOnTriangulation
// for every edge (new pocket edges after a cut are a common miss). Sample the
// 3D curve so wireframe and get_edge_lines keep a polyline for every id.
void sample_edge_curve(const TopoDS_Edge& edge, double deflection, std::vector<float>& pts) {
    if (BRep_Tool::Degenerated(edge)) return;
    try {
        BRepAdaptor_Curve curve(edge);
        if (curve.GetType() == GeomAbs_Line) {
            append_xyz(pts, curve.Value(curve.FirstParameter()));
            append_xyz(pts, curve.Value(curve.LastParameter()));
            return;
        }
        GCPnts_QuasiUniformDeflection samp(curve, deflection);
        if (samp.IsDone() && samp.NbPoints() >= 2) {
            for (int i = 1; i <= samp.NbPoints(); ++i) append_xyz(pts, samp.Value(i));
            return;
        }
        append_xyz(pts, curve.Value(curve.FirstParameter()));
        append_xyz(pts, curve.Value(curve.LastParameter()));
    } catch (...) {
    }
}

}  // namespace

BodyMesh tessellate_body(const Document& doc, const EntityId& body_id,
                         double linear_deflection, double angular_deflection,
                         bool isolate) {
    const Body* b = doc.body(body_id);
    if (!b) throw std::invalid_argument("tessellate_body: no such body");

    BodyMesh out;
    out.body = body_id;

    TopoDS_Shape work = b->shape;
    if (isolate) {
        BRepBuilderAPI_Copy copier(b->shape);
        work = copier.Shape();
    }

    // (Re)mesh. OCCT caches triangulation on the shape; this is idempotent
    // unless isolate copied first.
    BRepMesh_IncrementalMesh mesher(work, linear_deflection, /*isRelative=*/false,
                                    angular_deflection, /*parallel=*/false);

    sx::occt::ShapeIndexedMap face_map;
    TopExp::MapShapes(work, TopAbs_FACE, face_map);
    static const std::vector<EntityId> kEmptyIds;
    auto fit = b->subshape_ids.find(EntityKind::Face);
    const auto& face_ids = fit != b->subshape_ids.end() ? fit->second : kEmptyIds;

    for (int fi = 1; fi <= face_map.Extent(); ++fi) {
        const TopoDS_Face face = TopoDS::Face(face_map(fi));
        TopLoc_Location loc;
        Handle(Poly_Triangulation) tri = BRep_Tool::Triangulation(face, loc);
        if (tri.IsNull()) continue;

        if (static_cast<size_t>(fi - 1) >= face_ids.size()) continue;
        FaceMesh fm;
        fm.face = face_ids[static_cast<size_t>(fi - 1)];
        const gp_Trsf& trsf = loc.Transformation();
        const bool reversed = (face.Orientation() == TopAbs_REVERSED);

        const int nb_nodes = tri->NbNodes();
        fm.positions.reserve(static_cast<size_t>(nb_nodes) * 3);
        fm.normals.reserve(static_cast<size_t>(nb_nodes) * 3);

        // Ensure per-node normals exist (computed from surface UV).
        tri->ComputeNormals();

        for (int i = 1; i <= nb_nodes; ++i) {
            gp_Pnt p = tri->Node(i).Transformed(trsf);
            fm.positions.push_back(static_cast<float>(p.X()));
            fm.positions.push_back(static_cast<float>(p.Y()));
            fm.positions.push_back(static_cast<float>(p.Z()));
            gp_Dir n = tri->Normal(i);
            gp_Vec nv(n.XYZ());
            nv.Transform(trsf);  // rotate normal by location (no scale expected)
            if (reversed) nv.Reverse();
            fm.normals.push_back(static_cast<float>(nv.X()));
            fm.normals.push_back(static_cast<float>(nv.Y()));
            fm.normals.push_back(static_cast<float>(nv.Z()));
        }

        const int nb_tris = tri->NbTriangles();
        fm.indices.reserve(static_cast<size_t>(nb_tris) * 3);
        for (int i = 1; i <= nb_tris; ++i) {
            int n1, n2, n3;
            tri->Triangle(i).Get(n1, n2, n3);
            if (reversed) std::swap(n2, n3);
            fm.indices.push_back(static_cast<uint32_t>(n1 - 1));
            fm.indices.push_back(static_cast<uint32_t>(n2 - 1));
            fm.indices.push_back(static_cast<uint32_t>(n3 - 1));
        }
        out.faces.push_back(std::move(fm));
    }

    // Edge polylines from the triangulation (for wireframe overlay).
    sx::occt::ShapeIndexedMap edge_map;
    TopExp::MapShapes(work, TopAbs_EDGE, edge_map);
    auto eit = b->subshape_ids.find(EntityKind::Edge);
    const auto& edge_ids = eit != b->subshape_ids.end() ? eit->second : kEmptyIds;

    for (int ei = 1; ei <= edge_map.Extent(); ++ei) {
        if (static_cast<size_t>(ei - 1) >= edge_ids.size()) continue;
        const TopoDS_Edge edge = TopoDS::Edge(edge_map(ei));
        BodyMesh::EdgeLine el;
        el.edge = edge_ids[static_cast<size_t>(ei - 1)];

        TopLoc_Location loc;
        Handle(Poly_Polygon3D) poly = BRep_Tool::Polygon3D(edge, loc);
        if (!poly.IsNull()) {
            const gp_Trsf& trsf = loc.Transformation();
            for (int i = 1; i <= poly->NbNodes(); ++i) {
                gp_Pnt p = poly->Nodes().Value(i).Transformed(trsf);
                el.points.push_back(static_cast<float>(p.X()));
                el.points.push_back(static_cast<float>(p.Y()));
                el.points.push_back(static_cast<float>(p.Z()));
            }
        } else {
            // Fall back to polygon-on-triangulation from an adjacent face.
            Handle(Poly_Triangulation) tri;
            Handle(Poly_PolygonOnTriangulation) pot;
            BRep_Tool::PolygonOnTriangulation(edge, pot, tri, loc);
            if (!pot.IsNull() && !tri.IsNull()) {
                const gp_Trsf& trsf = loc.Transformation();
                for (int i = 1; i <= pot->NbNodes(); ++i) {
                    gp_Pnt p = tri->Node(pot->Nodes().Value(i)).Transformed(trsf);
                    el.points.push_back(static_cast<float>(p.X()));
                    el.points.push_back(static_cast<float>(p.Y()));
                    el.points.push_back(static_cast<float>(p.Z()));
                }
            }
        }
        if (el.points.size() < 6)
            sample_edge_curve(edge, linear_deflection, el.points);
        if (!el.points.empty()) out.edges.push_back(std::move(el));
    }

    return out;
}

PrintTriMesh tessellate_print(const Document& doc, const EntityId& body_id,
                              double linear_deflection, double angular_deflection) {
    const Body* b = doc.body(body_id);
    if (!b) throw std::invalid_argument("tessellate_print: no such body");

    BRepBuilderAPI_Copy copier(b->shape);
    TopoDS_Shape work = copier.Shape();
    BRepMesh_IncrementalMesh mesher(work, linear_deflection, /*isRelative=*/false,
                                    angular_deflection, /*parallel=*/false);
    (void)mesher;

    PrintTriMesh out;
    sx::occt::ShapeIndexedMap face_map;
    TopExp::MapShapes(work, TopAbs_FACE, face_map);
    for (int fi = 1; fi <= face_map.Extent(); ++fi) {
        const TopoDS_Face face = TopoDS::Face(face_map(fi));
        TopLoc_Location loc;
        Handle(Poly_Triangulation) tri = BRep_Tool::Triangulation(face, loc);
        if (tri.IsNull()) continue;
        const gp_Trsf& trsf = loc.Transformation();
        const bool reversed = (face.Orientation() == TopAbs_REVERSED);
        const uint32_t base = static_cast<uint32_t>(out.positions.size() / 3);
        const int nb_nodes = tri->NbNodes();
        for (int i = 1; i <= nb_nodes; ++i) {
            gp_Pnt p = tri->Node(i).Transformed(trsf);
            out.positions.push_back(p.X());
            out.positions.push_back(p.Y());
            out.positions.push_back(p.Z());
        }
        const int nb_tris = tri->NbTriangles();
        for (int i = 1; i <= nb_tris; ++i) {
            int n1, n2, n3;
            tri->Triangle(i).Get(n1, n2, n3);
            if (reversed) std::swap(n2, n3);
            out.indices.push_back(base + static_cast<uint32_t>(n1 - 1));
            out.indices.push_back(base + static_cast<uint32_t>(n2 - 1));
            out.indices.push_back(base + static_cast<uint32_t>(n3 - 1));
        }
    }
    return out;
}

}  // namespace sx
