#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <godot_cpp/core/class_db.hpp>

#include <cctype>
#include "sx/section_cap.hpp"
#include "sx/commands_boolean.hpp"
#include "sx/commands_draft.hpp"
#include "sx/commands_dress.hpp"
#include "sx/commands_graph.hpp"
#include "sx/commands_hollow.hpp"
#include "sx/commands_sketch.hpp"
#include "sx/commands_transform.hpp"
#include <cmath>
#include <limits>
#include <optional>
#include <BRepAdaptor_Surface.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Quaternion.hxx>
#include <gp_Vec.hxx>
#include <type_traits>
#include <variant>
#include "sx/assembly_ops.hpp"
#include "sx/autodim.hpp"
#include "sx/cam.hpp"
#include "sx/catalog.hpp"
#include "sx/diagnose.hpp"
#include "sx/drawing_doc.hpp"
#include "sx/drawings.hpp"
#include "sx/dxf.hpp"
#include "sx/exactness.hpp"
#include "sx/fea.hpp"
#include "sx/joints.hpp"
#include "sx/pdf.hpp"
#include "sx/print.hpp"
#include "sx/query.hpp"
#include "sx/rules.hpp"
#include "sx/sheet_metal.hpp"
#include "sx/sketch3d.hpp"
#include "sx/specialized.hpp"
#include "sx/thread_standards.hpp"
#include "sx/user_feature.hpp"
#include "sx/xref.hpp"
#include "sx/materials.hpp"
#include "sx/mates.hpp"
#include "sx/measure.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/sketch_json.hpp"
#include "sx/sketch_regions.hpp"
#include "sx_sketch.hpp"
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

#include "sx/cards.hpp"
#include "sx/context.hpp"
#include "sx/log.hpp"
#include "sx/pick.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sxp.hpp"
#include "sx/tessellate.hpp"

using namespace godot;

namespace sx_godot {
SxDocument::SxDocument() : doc_(std::make_unique<sx::Document>()) {}
void SxDocument::_bind_methods() {
    ClassDB::bind_method(D_METHOD("add_box", "dx", "dy", "dz", "origin"), &SxDocument::add_box);
    ClassDB::bind_method(D_METHOD("add_cylinder", "radius", "height", "origin"), &SxDocument::add_cylinder);
    ClassDB::bind_method(D_METHOD("add_sphere", "radius", "origin"), &SxDocument::add_sphere);
    ClassDB::bind_method(D_METHOD("add_cone", "r1", "r2", "height", "origin"), &SxDocument::add_cone);
    ClassDB::bind_method(D_METHOD("add_torus", "major_r", "minor_r", "origin"), &SxDocument::add_torus);
    ClassDB::bind_method(D_METHOD("extrude_sketch", "sketch", "distance", "symmetric"), &SxDocument::extrude_sketch);
    ClassDB::bind_method(D_METHOD("revolve_sketch", "sketch", "axis_point", "axis_dir", "angle"), &SxDocument::revolve_sketch);
    ClassDB::bind_method(D_METHOD("delete_body", "body_id"), &SxDocument::delete_body);
    ClassDB::bind_method(D_METHOD("translate_body", "body_id", "delta"), &SxDocument::translate_body);
    ClassDB::bind_method(D_METHOD("push_pull", "face_id", "distance"), &SxDocument::push_pull);
    ClassDB::bind_method(D_METHOD("boolean_op", "target_body", "tool_body", "op", "keep_tool"), &SxDocument::boolean_op);
    ClassDB::bind_method(D_METHOD("fillet_edges", "edge_ids", "radius"), &SxDocument::fillet_edges);
    ClassDB::bind_method(D_METHOD("chamfer_edges", "edge_ids", "distance"), &SxDocument::chamfer_edges);
    ClassDB::bind_method(D_METHOD("mirror_body", "body_id", "plane_point", "plane_normal", "keep_original"), &SxDocument::mirror_body);
    ClassDB::bind_method(D_METHOD("linear_pattern", "body_id", "direction", "spacing", "count"), &SxDocument::linear_pattern);
    ClassDB::bind_method(D_METHOD("circular_pattern", "body_id", "axis_point", "axis_dir", "count", "total_angle"), &SxDocument::circular_pattern);
    ClassDB::bind_method(D_METHOD("rotate_body", "body_id", "axis_point", "axis_dir", "angle"), &SxDocument::rotate_body);
    ClassDB::bind_method(D_METHOD("shell_body", "faces_to_remove", "thickness"), &SxDocument::shell_body);
    ClassDB::bind_method(D_METHOD("offset_body", "body_id", "offset"), &SxDocument::offset_body);
    ClassDB::bind_method(D_METHOD("draft_faces", "face_ids", "angle_deg", "pull_dir", "neutral_point",
                                  "neutral_normal"),
                         &SxDocument::draft_faces);
    ClassDB::bind_method(D_METHOD("measure_distance", "a", "b"), &SxDocument::measure_distance);
    ClassDB::bind_method(D_METHOD("closest_point_on", "shape_id", "from"),
                         &SxDocument::closest_point_on);
    ClassDB::bind_method(D_METHOD("face_midpoint", "face_id"), &SxDocument::face_midpoint);
    ClassDB::bind_method(D_METHOD("face_pick_point", "face_id"), &SxDocument::face_pick_point);
    ClassDB::bind_method(D_METHOD("measure_bbox", "id"), &SxDocument::measure_bbox);
    ClassDB::bind_method(D_METHOD("measure_mass", "body_id"), &SxDocument::measure_mass);
    ClassDB::bind_method(D_METHOD("measure_edge_length", "edge_id"), &SxDocument::measure_edge_length);
    ClassDB::bind_method(D_METHOD("measure_face_area", "face_id"), &SxDocument::measure_face_area);
    ClassDB::bind_method(D_METHOD("measure_face_angle", "f1", "f2"), &SxDocument::measure_face_angle);
    ClassDB::bind_method(D_METHOD("export_step", "path"), &SxDocument::export_step);
    ClassDB::bind_method(D_METHOD("export_stl", "path", "binary"), &SxDocument::export_stl);
    ClassDB::bind_method(D_METHOD("import_step", "path"), &SxDocument::import_step);
    ClassDB::bind_method(D_METHOD("import_stl", "path"), &SxDocument::import_stl);
    ClassDB::bind_method(D_METHOD("get_edge_ids", "body_id"), &SxDocument::get_edge_ids);
    ClassDB::bind_method(D_METHOD("undo"), &SxDocument::undo);
    ClassDB::bind_method(D_METHOD("redo"), &SxDocument::redo);
    ClassDB::bind_method(D_METHOD("can_undo"), &SxDocument::can_undo);
    ClassDB::bind_method(D_METHOD("can_redo"), &SxDocument::can_redo);
    ClassDB::bind_method(D_METHOD("undo_labels"), &SxDocument::undo_labels);
    ClassDB::bind_method(D_METHOD("redo_labels"), &SxDocument::redo_labels);
    ClassDB::bind_method(D_METHOD("body_ids"), &SxDocument::body_ids);
    ClassDB::bind_method(D_METHOD("body_name", "body_id"), &SxDocument::body_name);
    ClassDB::bind_method(D_METHOD("rename_body", "body_id", "name"), &SxDocument::rename_body);
    ClassDB::bind_method(D_METHOD("set_body_color", "body_id", "color"), &SxDocument::set_body_color);
    ClassDB::bind_method(D_METHOD("get_body_color", "body_id"), &SxDocument::get_body_color);
    ClassDB::bind_method(D_METHOD("set_body_material", "body_id", "material"),
                         &SxDocument::set_body_material);
    ClassDB::bind_method(D_METHOD("set_instance_material", "instance_id", "material"),
                         &SxDocument::set_instance_material);
    ClassDB::bind_method(D_METHOD("body_material", "body_id"), &SxDocument::body_material);
    ClassDB::bind_method(D_METHOD("material_list"), &SxDocument::material_list);
    ClassDB::bind_method(D_METHOD("material_card", "name_or_id"), &SxDocument::material_card);
    ClassDB::bind_method(D_METHOD("save_configuration", "name"), &SxDocument::save_configuration);
    ClassDB::bind_method(D_METHOD("activate_configuration", "name"),
                         &SxDocument::activate_configuration);
    ClassDB::bind_method(D_METHOD("remove_configuration", "name"),
                         &SxDocument::remove_configuration);
    ClassDB::bind_method(D_METHOD("configuration_list"), &SxDocument::configuration_list);
    ClassDB::bind_method(D_METHOD("active_configuration"), &SxDocument::active_configuration);
    ClassDB::bind_method(D_METHOD("body_volume", "body_id"), &SxDocument::body_volume);
    ClassDB::bind_method(D_METHOD("exactness_report", "body_id"), &SxDocument::exactness_report,
                         DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("revision"), &SxDocument::revision);
    ClassDB::bind_method(D_METHOD("kind"), &SxDocument::kind);
    ClassDB::bind_method(D_METHOD("set_kind", "kind"), &SxDocument::set_kind);
    ClassDB::bind_method(D_METHOD("get_mesh", "body_id"), &SxDocument::get_mesh);
    ClassDB::bind_method(D_METHOD("get_faces_mesh", "body_id", "face_ids"),
                         &SxDocument::get_faces_mesh);
    ClassDB::bind_method(D_METHOD("section_cap_mesh", "body_id", "point", "normal"),
                         &SxDocument::section_cap_mesh);
    ClassDB::bind_method(D_METHOD("get_face_ids", "body_id"), &SxDocument::get_face_ids);
    ClassDB::bind_method(D_METHOD("edges_of_face", "face_id"), &SxDocument::edges_of_face);
    ClassDB::bind_method(D_METHOD("sketch_region_at", "sketch", "face_id", "u", "v"),
                         &SxDocument::sketch_region_at);
    ClassDB::bind_method(D_METHOD("sketch_region_outlines", "sketch", "face_id"),
                         &SxDocument::sketch_region_outlines);
    ClassDB::bind_method(D_METHOD("get_edge_lines", "body_id"), &SxDocument::get_edge_lines);
    ClassDB::bind_method(D_METHOD("circles_on_plane", "origin", "x_dir", "y_dir"),
                         &SxDocument::circles_on_plane);
    ClassDB::bind_method(D_METHOD("pierce_uvs", "origin", "x_dir", "y_dir"),
                         &SxDocument::pierce_uvs);
    ClassDB::bind_method(D_METHOD("pick", "origin", "direction"), &SxDocument::pick);
    ClassDB::bind_method(D_METHOD("pick_body", "body_id", "origin", "direction"),
                         &SxDocument::pick_body);
    ClassDB::bind_method(D_METHOD("card_markdown", "entity_id"), &SxDocument::card_markdown);
    ClassDB::bind_method(D_METHOD("set_card_alias", "entity_id", "text"), &SxDocument::set_card_alias);
    ClassDB::bind_method(D_METHOD("set_card_notes", "entity_id", "text"), &SxDocument::set_card_notes);
    ClassDB::bind_method(D_METHOD("get_card_alias", "entity_id"), &SxDocument::get_card_alias);
    ClassDB::bind_method(D_METHOD("get_card_notes", "entity_id"), &SxDocument::get_card_notes);
    ClassDB::bind_method(D_METHOD("export_context"), &SxDocument::export_context);
    ClassDB::bind_method(D_METHOD("graph_features"), &SxDocument::graph_features);
    ClassDB::bind_method(D_METHOD("graph_warnings"), &SxDocument::graph_warnings);
    ClassDB::bind_method(D_METHOD("set_kernel_log", "path"), &SxDocument::set_kernel_log);
    ClassDB::bind_method(D_METHOD("graph_add_primitive", "kind", "a", "b", "c", "origin"), &SxDocument::graph_add_primitive);
    ClassDB::bind_method(D_METHOD("graph_add_sketch", "sketch"), &SxDocument::graph_add_sketch);
    ClassDB::bind_method(D_METHOD("graph_get_sketch", "fid"), &SxDocument::graph_get_sketch);
    ClassDB::bind_method(D_METHOD("graph_update_sketch", "fid", "sketch"),
                         &SxDocument::graph_update_sketch);
    ClassDB::bind_method(D_METHOD("sketch_add_external_edge", "sketch_id", "edge_id"),
                         &SxDocument::sketch_add_external_edge);
    ClassDB::bind_method(D_METHOD("graph_add_extrude", "sketch_fid", "distance", "symmetric", "op",
                                  "target_fid", "end", "thin_thickness", "thin_type", "flip_side",
                                  "selected_contours", "to_face", "draft_deg", "draft_inward"),
                         &SxDocument::graph_add_extrude, DEFVAL(String("blind")), DEFVAL(0.0),
                         DEFVAL(String("one_side")), DEFVAL(false), DEFVAL(Array()),
                         DEFVAL(String()), DEFVAL(0.0), DEFVAL(true));
    ClassDB::bind_method(D_METHOD("graph_add_revolve", "sketch_fid", "axis_point", "axis_dir", "angle", "op", "target_fid"), &SxDocument::graph_add_revolve);
    ClassDB::bind_method(D_METHOD("graph_add_sweep", "sketch_fid", "path"), &SxDocument::graph_add_sweep);
    ClassDB::bind_method(D_METHOD("graph_add_sweep_along_path", "sketch_fid", "path_fid",
                                  "guide_fids", "contact"),
                         &SxDocument::graph_add_sweep_along_path, DEFVAL(PackedStringArray()),
                         DEFVAL(false));
    ClassDB::bind_method(D_METHOD("graph_add_path", "sketch_fids", "mode"), &SxDocument::graph_add_path);
    ClassDB::bind_method(D_METHOD("graph_add_loft", "sketch_fids", "ruled", "guide_fids"),
                         &SxDocument::graph_add_loft, DEFVAL(PackedStringArray()));
    ClassDB::bind_method(D_METHOD("graph_add_fillet", "target_fid", "edge_ids", "radius"), &SxDocument::graph_add_fillet);
    ClassDB::bind_method(D_METHOD("graph_add_chamfer", "target_fid", "edge_ids", "distance"), &SxDocument::graph_add_chamfer);
    ClassDB::bind_method(D_METHOD("graph_add_hole", "target_fid", "type", "position", "direction",
                                  "diameter", "depth", "cb_diameter", "cb_depth", "cs_diameter",
                                  "cs_angle_deg"),
                         &SxDocument::graph_add_hole);
    ClassDB::bind_method(D_METHOD("graph_add_import_step", "path", "scale"),
                         &SxDocument::graph_add_import_step);
    ClassDB::bind_method(D_METHOD("graph_add_import_stl", "path", "scale"),
                         &SxDocument::graph_add_import_stl);
    ClassDB::bind_method(D_METHOD("graph_add_feature", "type", "params_json", "name"),
                         &SxDocument::graph_add_feature, DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("import_openscad", "source", "path"),
                         &SxDocument::import_openscad, DEFVAL(String()), DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("export_3mf_for_body", "body_id", "path"),
                         &SxDocument::export_3mf_for_body);
    ClassDB::bind_method(D_METHOD("graph_add_boolean", "op", "target_fid", "tool_fid"),
                         &SxDocument::graph_add_boolean);
    ClassDB::bind_method(D_METHOD("graph_set_params", "fid", "params_json"), &SxDocument::graph_set_params);
    ClassDB::bind_method(D_METHOD("graph_set_params_no_regen", "fid", "params_json"),
                         &SxDocument::graph_set_params_no_regen);
    ClassDB::bind_method(D_METHOD("graph_set_suppressed", "fid", "suppressed"), &SxDocument::graph_set_suppressed);
    ClassDB::bind_method(D_METHOD("graph_remove", "fid"), &SxDocument::graph_remove);
    ClassDB::bind_method(D_METHOD("graph_move", "fid", "new_index"), &SxDocument::graph_move);
    ClassDB::bind_method(D_METHOD("graph_rename", "fid", "name"), &SxDocument::graph_rename);
    ClassDB::bind_method(D_METHOD("graph_rename_no_undo", "fid", "name"),
                         &SxDocument::graph_rename_no_undo);
    ClassDB::bind_method(D_METHOD("graph_set_rollback", "index"), &SxDocument::graph_set_rollback);
    ClassDB::bind_method(D_METHOD("graph_rollback"), &SxDocument::graph_rollback);
    ClassDB::bind_method(D_METHOD("graph_regenerate"), &SxDocument::graph_regenerate);
    ClassDB::bind_method(D_METHOD("graph_last_result"), &SxDocument::graph_last_result);
    ClassDB::bind_method(D_METHOD("set_variable", "name", "expr"), &SxDocument::set_variable);
    ClassDB::bind_method(D_METHOD("remove_variable", "name"), &SxDocument::remove_variable);
    ClassDB::bind_method(D_METHOD("last_graph_error"), &SxDocument::last_graph_error);
    ClassDB::bind_method(D_METHOD("list_variables"), &SxDocument::list_variables);
    ClassDB::bind_method(D_METHOD("list_all_parameters"), &SxDocument::list_all_parameters);
    ClassDB::bind_method(D_METHOD("set_variable_meta", "name", "meta"), &SxDocument::set_variable_meta);
    ClassDB::bind_method(D_METHOD("promote_variable", "model_key", "user_name"),
                         &SxDocument::promote_variable);
    ClassDB::bind_method(D_METHOD("set_model_parameter", "model_key", "expr"),
                         &SxDocument::set_model_parameter);
    ClassDB::bind_method(D_METHOD("emit_parameter_schema"), &SxDocument::emit_parameter_schema);
    ClassDB::bind_method(D_METHOD("apply_parameter_batch", "overrides"),
                         &SxDocument::apply_parameter_batch);
    ClassDB::bind_method(D_METHOD("export_variants"), &SxDocument::export_variants);
    ClassDB::bind_method(D_METHOD("configurations_report"), &SxDocument::configurations_report);
    ClassDB::bind_method(D_METHOD("customize_render", "params_json", "out_path"),
                         &SxDocument::customize_render);
    ClassDB::bind_method(D_METHOD("save", "path"), &SxDocument::save);
    ClassDB::bind_method(D_METHOD("load", "path"), &SxDocument::load);
    ClassDB::bind_method(D_METHOD("insert_sxp", "path", "translation"), &SxDocument::insert_sxp);
    ClassDB::bind_method(D_METHOD("sxp_component_info", "path"), &SxDocument::sxp_component_info);
    ClassDB::bind_method(D_METHOD("add_datum_plane", "point", "normal"),
                         &SxDocument::add_datum_plane);
    ClassDB::bind_method(D_METHOD("add_datum_axis", "point", "dir"),
                         &SxDocument::add_datum_axis);
    ClassDB::bind_method(D_METHOD("add_datum_point", "p"), &SxDocument::add_datum_point);
    ClassDB::bind_method(D_METHOD("graph_add_datum_plane", "origin", "normal"),
                         &SxDocument::graph_add_datum_plane);
    ClassDB::bind_method(D_METHOD("graph_add_datum_axis", "point", "direction"),
                         &SxDocument::graph_add_datum_axis);
    ClassDB::bind_method(D_METHOD("graph_add_datum_point", "position"),
                         &SxDocument::graph_add_datum_point);
    ClassDB::bind_method(D_METHOD("datum_list"), &SxDocument::datum_list);
    ClassDB::bind_method(D_METHOD("remove_datum", "id"), &SxDocument::remove_datum);
    ClassDB::bind_method(D_METHOD("rename_datum", "id", "name"), &SxDocument::rename_datum);
    ClassDB::bind_method(D_METHOD("add_instance", "source_body", "translation", "rotation_axis",
                                  "rotation_angle_deg", "name"),
                         &SxDocument::add_instance);
    ClassDB::bind_method(D_METHOD("instance_list"), &SxDocument::instance_list);
    ClassDB::bind_method(D_METHOD("remove_instance", "id"), &SxDocument::remove_instance);
    ClassDB::bind_method(D_METHOD("set_instance_transform", "id", "translation", "rotation_axis",
                                  "rotation_angle_deg"),
                         &SxDocument::set_instance_transform);
    ClassDB::bind_method(D_METHOD("set_instance_fixed", "id", "fixed"),
                         &SxDocument::set_instance_fixed);
    ClassDB::bind_method(D_METHOD("add_mate", "type", "instance_a", "face_a", "instance_b",
                                  "face_b", "offset", "flip", "name"),
                         &SxDocument::add_mate);
    ClassDB::bind_method(D_METHOD("mate_list"), &SxDocument::mate_list);
    ClassDB::bind_method(D_METHOD("remove_mate", "id"), &SxDocument::remove_mate);
    ClassDB::bind_method(D_METHOD("solve_mates"), &SxDocument::solve_mates);
    ClassDB::bind_method(D_METHOD("implicit_connector", "instance", "face"),
                         &SxDocument::implicit_connector);
    ClassDB::bind_method(D_METHOD("connector_list"), &SxDocument::connector_list);
    ClassDB::bind_method(D_METHOD("add_joint", "type", "instance_a", "face_a", "instance_b",
                                  "face_b", "name"),
                         &SxDocument::add_joint);
    ClassDB::bind_method(D_METHOD("joint_list"), &SxDocument::joint_list);
    ClassDB::bind_method(D_METHOD("remove_joint", "id"), &SxDocument::remove_joint);
    ClassDB::bind_method(D_METHOD("set_joint_value", "id", "value"), &SxDocument::set_joint_value);
    ClassDB::bind_method(D_METHOD("solve_joints"), &SxDocument::solve_joints);
    ClassDB::bind_method(D_METHOD("solve_aki"), &SxDocument::solve_aki);
    ClassDB::bind_method(D_METHOD("set_joint_limits", "id", "min", "max", "enabled"),
                         &SxDocument::set_joint_limits);
    ClassDB::bind_method(D_METHOD("set_mate_limits", "id", "min", "max", "enabled"),
                         &SxDocument::set_mate_limits);
    ClassDB::bind_method(D_METHOD("add_as_built_joint", "type", "instance_a", "face_a", "instance_b",
                                  "face_b", "name"),
                         &SxDocument::add_as_built_joint);
    ClassDB::bind_method(D_METHOD("add_coupler", "driver", "driven", "ratio", "mode", "name"),
                         &SxDocument::add_coupler);
    ClassDB::bind_method(D_METHOD("set_coupler", "id", "ratio", "mode"), &SxDocument::set_coupler);
    ClassDB::bind_method(D_METHOD("remove_coupler", "id"), &SxDocument::remove_coupler);
    ClassDB::bind_method(D_METHOD("coupler_list"), &SxDocument::coupler_list);
    ClassDB::bind_method(D_METHOD("aki_interference", "ignore_smaller_than_mm", "fit_tolerance_mm"),
                         &SxDocument::aki_interference, DEFVAL(0.0), DEFVAL(0.5));
    ClassDB::bind_method(D_METHOD("aki_clearance", "a", "b"), &SxDocument::aki_clearance);
    ClassDB::bind_method(D_METHOD("aki_sweep", "joint", "from", "to"), &SxDocument::aki_sweep);
    ClassDB::bind_method(D_METHOD("aki_fit_check"), &SxDocument::aki_fit_check);
    ClassDB::bind_method(D_METHOD("explode_assembly", "factor"), &SxDocument::explode_assembly);
    ClassDB::bind_method(D_METHOD("is_exploded"), &SxDocument::is_exploded);
    ClassDB::bind_method(D_METHOD("pattern_instance", "instance", "count", "total_angle"),
                         &SxDocument::pattern_instance);
    ClassDB::bind_method(D_METHOD("graph_add_extrude_end", "sketch_fid", "distance", "end", "op",
                                  "target_fid"),
                         &SxDocument::graph_add_extrude_end);
    ClassDB::bind_method(D_METHOD("graph_add_fillet_var", "target_fid", "edge_ids", "radius",
                                  "radius2"),
                         &SxDocument::graph_add_fillet_var);
    ClassDB::bind_method(D_METHOD("graph_add_direct_edit", "target_fid", "kind", "face_id",
                                  "distance", "direction"),
                         &SxDocument::graph_add_direct_edit);
    ClassDB::bind_method(D_METHOD("graph_add_holes", "target_fid", "type", "positions", "direction",
                                  "diameter", "depth", "cb_diameter", "cb_depth", "cs_diameter",
                                  "cs_angle_deg"),
                         &SxDocument::graph_add_holes, DEFVAL(0.0), DEFVAL(0.0), DEFVAL(0.0),
                         DEFVAL(90.0));
    ClassDB::bind_method(D_METHOD("graph_add_shell", "target_fid", "face_ids", "thickness"),
                         &SxDocument::graph_add_shell);
    ClassDB::bind_method(D_METHOD("graph_add_draft", "target_fid", "face_ids", "angle_deg",
                                  "pull_dir", "neutral_point", "neutral_normal"),
                         &SxDocument::graph_add_draft);
    ClassDB::bind_method(D_METHOD("graph_add_offset", "target_fid", "offset"),
                         &SxDocument::graph_add_offset);
    ClassDB::bind_method(D_METHOD("graph_add_push_pull", "target_fid", "face_id", "distance"),
                         &SxDocument::graph_add_push_pull);
    ClassDB::bind_method(D_METHOD("graph_add_mirror", "target_fid", "plane_point", "plane_normal",
                                  "source_feature_ids", "exact_plane"),
                         &SxDocument::graph_add_mirror, DEFVAL(PackedStringArray()),
                         DEFVAL(PackedFloat64Array()));
    ClassDB::bind_method(D_METHOD("graph_add_linear_pattern", "target_fid", "direction", "spacing",
                                  "count"),
                         &SxDocument::graph_add_linear_pattern);
    ClassDB::bind_method(D_METHOD("graph_add_circular_pattern", "target_fid", "axis_point",
                                  "axis_dir", "count", "total_angle"),
                         &SxDocument::graph_add_circular_pattern);
    ClassDB::bind_method(D_METHOD("graph_add_thread", "target_fid", "major_radius", "pitch", "turns",
                                  "depth", "profile_angle_deg", "axis_point", "axis_dir"),
                         &SxDocument::graph_add_thread);
    ClassDB::bind_method(D_METHOD("graph_add_helix", "profile_radius", "helix_radius", "pitch",
                                  "turns", "left_handed", "axis_point", "axis_dir"),
                         &SxDocument::graph_add_helix);
    ClassDB::bind_method(D_METHOD("interference_volume", "body_a", "body_b"),
                         &SxDocument::interference_volume);
    ClassDB::bind_method(D_METHOD("import_dxf", "path"), &SxDocument::import_dxf);
    ClassDB::bind_method(D_METHOD("export_3mf", "path"), &SxDocument::export_3mf);
    ClassDB::bind_method(D_METHOD("last_export_error"), &SxDocument::last_export_error);
    ClassDB::bind_method(D_METHOD("export_gltf", "path"), &SxDocument::export_gltf);
    ClassDB::bind_method(D_METHOD("heal_report", "fid"), &SxDocument::heal_report);
    ClassDB::bind_method(
        D_METHOD("graph_add_rib", "target_fid", "sketch_fid", "thickness", "height", "flip"),
        &SxDocument::graph_add_rib, DEFVAL(false));
    ClassDB::bind_method(
        D_METHOD("graph_add_flange", "length", "thickness", "k_factor", "radius", "width"),
        &SxDocument::graph_add_flange, DEFVAL(30.0));
    ClassDB::bind_method(D_METHOD("graph_add_frame", "path", "profile_w", "profile_h"),
                         &SxDocument::graph_add_frame);
    ClassDB::bind_method(D_METHOD("run_query", "query"), &SxDocument::run_query);
    ClassDB::bind_method(D_METHOD("list_topo_refs"), &SxDocument::list_topo_refs);
    ClassDB::bind_method(D_METHOD("encode_topo_ref", "id"), &SxDocument::encode_topo_ref);
    ClassDB::bind_method(D_METHOD("resolve_topo_ref", "text"), &SxDocument::resolve_topo_ref);
    ClassDB::bind_method(D_METHOD("valid_select_rules", "seeds"), &SxDocument::valid_select_rules);
    ClassDB::bind_method(D_METHOD("select_rule", "seeds", "rule", "params"),
                         &SxDocument::select_rule, DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("eval_selector", "query"), &SxDocument::eval_selector);
    ClassDB::bind_method(D_METHOD("card_digest", "fid"), &SxDocument::card_digest);
    ClassDB::bind_method(D_METHOD("apply_rule", "when", "then"), &SxDocument::apply_rule);
    ClassDB::bind_method(D_METHOD("crank_slider_x", "crank", "rod", "theta"),
                         &SxDocument::crank_slider_x);
    ClassDB::bind_method(D_METHOD("sheet_flat_length", "leg1", "leg2", "thickness", "k_factor",
                                  "radius"),
                         &SxDocument::sheet_flat_length);
    ClassDB::bind_method(D_METHOD("cam_pocket", "x0", "y0", "x1", "y1", "depth", "stepover"),
                         &SxDocument::cam_pocket);
    ClassDB::bind_method(D_METHOD("cam_post_gcode", "points", "feed"), &SxDocument::cam_post_gcode);
    ClassDB::bind_method(D_METHOD("fea_cantilever", "force_n", "length_mm", "e_mpa", "width_mm",
                                  "thickness_mm"),
                         &SxDocument::fea_cantilever);
    ClassDB::bind_method(D_METHOD("catalog_fastener", "designation"),
                         &SxDocument::catalog_fastener);
    ClassDB::bind_method(D_METHOD("export_drawing_svg", "path", "scale"),
                         &SxDocument::export_drawing_svg);
    ClassDB::bind_method(D_METHOD("capture_context", "source_body", "name"),
                         &SxDocument::capture_context);
    ClassDB::bind_method(D_METHOD("is_context_stale", "context_id"), &SxDocument::is_context_stale);
    ClassDB::bind_method(D_METHOD("update_context", "context_id"), &SxDocument::update_context);
    ClassDB::bind_method(D_METHOD("graph_add_in_context", "context_id", "a", "b"),
                         &SxDocument::graph_add_in_context);
    ClassDB::bind_method(D_METHOD("context_list"), &SxDocument::context_list);
    ClassDB::bind_method(D_METHOD("split_body", "args"), &SxDocument::split_body);
    ClassDB::bind_method(D_METHOD("update_split_cutter", "feature", "patch"),
                         &SxDocument::update_split_cutter);
    ClassDB::bind_method(D_METHOD("in_context_link", "args"), &SxDocument::in_context_link);
    ClassDB::bind_method(D_METHOD("in_context_lip", "args"), &SxDocument::in_context_lip);
    ClassDB::bind_method(D_METHOD("in_context_status_query", "id"),
                         &SxDocument::in_context_status_query);
    ClassDB::bind_method(D_METHOD("in_context_update", "id"), &SxDocument::in_context_update);
    ClassDB::bind_method(D_METHOD("insert_text", "args"), &SxDocument::insert_text);
    ClassDB::bind_method(D_METHOD("insert_snap_tab", "args"), &SxDocument::insert_snap_tab);
    ClassDB::bind_method(D_METHOD("insert_project_cut", "args"), &SxDocument::insert_project_cut);
    ClassDB::bind_method(D_METHOD("build_enclosure", "stage", "board_path"),
                         &SxDocument::build_enclosure, DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("write_board_step", "path"), &SxDocument::write_board_step);
    ClassDB::bind_method(D_METHOD("auto_split_for_bed", "args"), &SxDocument::auto_split_for_bed);
    ClassDB::bind_method(D_METHOD("split_colour_bands", "args"), &SxDocument::split_colour_bands);
    ClassDB::bind_method(D_METHOD("make_printable_checklist"), &SxDocument::make_printable_checklist);
    ClassDB::bind_method(D_METHOD("insert_dovetail_connector", "args"),
                         &SxDocument::insert_dovetail_connector);
    ClassDB::bind_method(D_METHOD("ensure_drawing_sheet"), &SxDocument::ensure_drawing_sheet);
    ClassDB::bind_method(D_METHOD("add_drawing_dim", "entity_a", "entity_b"),
                         &SxDocument::add_drawing_dim, DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("refresh_drawing_dims"), &SxDocument::refresh_drawing_dims);
    ClassDB::bind_method(D_METHOD("bom_rows"), &SxDocument::bom_rows);
    ClassDB::bind_method(D_METHOD("drawing_preview"), &SxDocument::drawing_preview);
    ClassDB::bind_method(D_METHOD("export_drawing_dxf", "path"), &SxDocument::export_drawing_dxf);
    ClassDB::bind_method(D_METHOD("export_drawing_pdf", "path"), &SxDocument::export_drawing_pdf);
    ClassDB::bind_method(D_METHOD("graph_add_convert_sheet", "target_fid"),
                         &SxDocument::graph_add_convert_sheet);
    ClassDB::bind_method(D_METHOD("add_weld", "edge", "symbol", "size"), &SxDocument::add_weld);
    ClassDB::bind_method(D_METHOD("weld_list"), &SxDocument::weld_list);
    ClassDB::bind_method(D_METHOD("diagnose_feature", "fid"), &SxDocument::diagnose_feature);
    ClassDB::bind_method(D_METHOD("auto_dimension"), &SxDocument::auto_dimension);
    ClassDB::bind_method(D_METHOD("add_weak_dims"), &SxDocument::add_weak_dims);
    ClassDB::bind_method(D_METHOD("propose_chips"), &SxDocument::propose_chips);
    ClassDB::bind_method(D_METHOD("graph_add_user_csink", "target_fid", "pos", "diameter", "depth",
                                  "cs_diameter"),
                         &SxDocument::graph_add_user_csink);
    ClassDB::bind_method(D_METHOD("validate_custom_feature_json", "recipe_json"),
                         &SxDocument::validate_custom_feature_json);
    ClassDB::bind_method(D_METHOD("dump_custom_feature_json", "recipe_json"),
                         &SxDocument::dump_custom_feature_json);
    ClassDB::bind_method(D_METHOD("graph_add_custom_feature", "recipe_json", "args_json"),
                         &SxDocument::graph_add_custom_feature, DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("add_sketch3d", "points"), &SxDocument::add_sketch3d);
    ClassDB::bind_method(D_METHOD("convert_edges", "sketch_fid", "edge_ids"),
                         &SxDocument::convert_edges);
    ClassDB::bind_method(D_METHOD("pdm_commit", "message"), &SxDocument::pdm_commit);
    ClassDB::bind_method(D_METHOD("pdm_log"), &SxDocument::pdm_log);
    ClassDB::bind_method(D_METHOD("print_analyze", "body_id"), &SxDocument::print_analyze,
                         DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("print_orient", "body_id"), &SxDocument::print_orient,
                         DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("print_setup"), &SxDocument::print_setup);
    ClassDB::bind_method(D_METHOD("set_print_setup", "setup"), &SxDocument::set_print_setup);
    ClassDB::bind_method(D_METHOD("set_print_min_wall", "mm"), &SxDocument::set_print_min_wall);
    ClassDB::bind_method(D_METHOD("list_fit_profiles"), &SxDocument::list_fit_profiles);
    ClassDB::bind_method(D_METHOD("get_fit_profile", "id"), &SxDocument::get_fit_profile,
                         DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("set_fit_profile", "profile"), &SxDocument::set_fit_profile);
    ClassDB::bind_method(D_METHOD("print_check_overhangs", "overhang_deg"),
                         &SxDocument::print_check_overhangs, DEFVAL(-1.0));
    ClassDB::bind_method(D_METHOD("print_check_min_wall", "min_wall_mm"),
                         &SxDocument::print_check_min_wall, DEFVAL(-1.0));
    ClassDB::bind_method(D_METHOD("print_detect_bed_faces"), &SxDocument::print_detect_bed_faces);
    ClassDB::bind_method(D_METHOD("print_check_clearance"), &SxDocument::print_check_clearance);
    ClassDB::bind_method(D_METHOD("print_bed_edges"), &SxDocument::print_bed_edges);
    ClassDB::bind_method(D_METHOD("print_bed_edge_chamfer", "distance"),
                         &SxDocument::print_bed_edge_chamfer, DEFVAL(-1.0));
    ClassDB::bind_method(D_METHOD("offset_faces_clearance", "faces", "fit", "distance_mm"),
                         &SxDocument::offset_faces_clearance, DEFVAL(PackedStringArray()),
                         DEFVAL(String()), DEFVAL(-1.0));
    ClassDB::bind_method(D_METHOD("build_hinge", "stage", "params"), &SxDocument::build_hinge,
                         DEFVAL(String("print")), DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("hinge_dims"), &SxDocument::hinge_dims);
    ClassDB::bind_method(D_METHOD("add_gear", "params"), &SxDocument::add_gear,
                         DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("build_planetary", "params"), &SxDocument::build_planetary,
                         DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("gearbox_dims"), &SxDocument::gearbox_dims);
    ClassDB::bind_method(D_METHOD("build_manifold", "params"), &SxDocument::build_manifold,
                         DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("check_manifold_channels", "args"),
                         &SxDocument::check_manifold_channels, DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("manifold_dims"), &SxDocument::manifold_dims);
    ClassDB::bind_method(D_METHOD("insert_heat_set_insert", "args"),
                         &SxDocument::insert_heat_set_insert, DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("insert_captive_nut", "args"), &SxDocument::insert_captive_nut,
                         DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("catalog_fitting", "id"), &SxDocument::catalog_fitting);
    ClassDB::bind_method(D_METHOD("catalog_insert_and_mate", "args"),
                         &SxDocument::catalog_insert_and_mate, DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("print_set_orientation", "rot_or_face"),
                         &SxDocument::print_set_orientation);
    ClassDB::bind_method(D_METHOD("generate_clearance_gauge", "spec"),
                         &SxDocument::generate_clearance_gauge, DEFVAL(Dictionary()));
    ClassDB::bind_method(D_METHOD("measure_gauge_gaps"), &SxDocument::measure_gauge_gaps);
    ClassDB::bind_method(D_METHOD("calibrate_fit_profile", "args"),
                         &SxDocument::calibrate_fit_profile);
    ClassDB::bind_method(D_METHOD("thread_table"), &SxDocument::thread_table);
    ClassDB::bind_method(D_METHOD("thread_spec", "designation"), &SxDocument::thread_spec);
    ClassDB::bind_method(D_METHOD("build_c_clamp", "stage"), &SxDocument::build_c_clamp,
                         DEFVAL(String("print")));
    ClassDB::bind_method(D_METHOD("c_clamp_dims"), &SxDocument::c_clamp_dims);
    ClassDB::bind_method(D_METHOD("build_pliers", "stage"), &SxDocument::build_pliers,
                         DEFVAL(String("print")));
    ClassDB::bind_method(D_METHOD("pliers_dims"), &SxDocument::pliers_dims);
    ClassDB::bind_method(D_METHOD("pliers_fine_detail", "nozzle_mm"),
                         &SxDocument::pliers_fine_detail, DEFVAL(0.4));
    ClassDB::bind_method(D_METHOD("add_printable_thread", "params"),
                         &SxDocument::add_printable_thread);
    ClassDB::bind_method(D_METHOD("describe_model_json"), &SxDocument::describe_model_json);
    ClassDB::bind_method(D_METHOD("describe_model_compact_json"),
                         &SxDocument::describe_model_compact_json);
    ClassDB::bind_method(D_METHOD("describe_face_json", "id"), &SxDocument::describe_face_json);
    ClassDB::bind_method(D_METHOD("describe_edge_json", "id"), &SxDocument::describe_edge_json);
    ClassDB::bind_method(D_METHOD("verify_spec_json", "spec_json"), &SxDocument::verify_spec_json);
    ClassDB::bind_method(D_METHOD("fillet_dry_run_json", "body_id", "edge_ids"),
                         &SxDocument::fillet_dry_run_json, DEFVAL(PackedStringArray()));
    ClassDB::bind_method(D_METHOD("shell_dry_run_json", "body_id"),
                         &SxDocument::shell_dry_run_json);
    ClassDB::bind_method(D_METHOD("sim_stability", "bodies", "frame", "gravity", "contact_tol_mm",
                                  "material"),
                         &SxDocument::sim_stability, DEFVAL(PackedStringArray()), DEFVAL("as_placed"),
                         DEFVAL(PackedFloat64Array()), DEFVAL(0.05), DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("sim_motion", "joint", "from", "to", "steps"),
                         &SxDocument::sim_motion, DEFVAL(24));
    ClassDB::bind_method(D_METHOD("sim_drop", "bodies", "frame", "height_mm"), &SxDocument::sim_drop,
                         DEFVAL(PackedStringArray()), DEFVAL("print"), DEFVAL(50.0));
    ClassDB::bind_method(D_METHOD("sim_quick_cantilever", "force_n", "length_mm", "e_mpa", "width_mm",
                                  "thickness_mm"),
                         &SxDocument::sim_quick_cantilever);
    ClassDB::bind_method(D_METHOD("sim_quick_hoop", "pressure_mpa", "radius_mm", "thickness_mm"),
                         &SxDocument::sim_quick_hoop);
    ClassDB::bind_method(D_METHOD("sim_quick_beam", "force_n", "length_mm", "e_mpa", "i_mm4"),
                         &SxDocument::sim_quick_beam);
    ClassDB::bind_method(D_METHOD("print_mesh_points", "body_id"), &SxDocument::print_mesh_points);
}

}  // namespace sx_godot
