#pragma once
// Thin GDExtension facade over kernel sim (Dictionaries / Packed arrays only).

#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

namespace sx_godot {

class SxDocument;

class SxSim : public godot::RefCounted {
    GDCLASS(SxSim, godot::RefCounted)

public:
    SxSim() = default;
    ~SxSim() override = default;

    void bind(const godot::Ref<SxDocument>& doc);

    godot::Dictionary stability(const godot::PackedStringArray& bodies, const godot::String& frame,
                                const godot::PackedFloat64Array& gravity, double contact_tol_mm,
                                const godot::String& material) const;
    godot::Dictionary motion(const godot::String& joint, double from, double to, int steps) const;
    godot::Dictionary drop(const godot::PackedStringArray& bodies, const godot::String& frame,
                           double height_mm) const;
    godot::Dictionary quick_cantilever(double force_n, double length_mm, double e_mpa,
                                       double width_mm, double thickness_mm) const;
    godot::Dictionary quick_hoop(double pressure_mpa, double radius_mm, double thickness_mm) const;
    godot::Dictionary quick_beam(double force_n, double length_mm, double e_mpa,
                                 double i_mm4) const;
    godot::PackedVector3Array print_mesh_points(const godot::String& body_id) const;

protected:
    static void _bind_methods();

private:
    godot::Ref<SxDocument> doc_;
};

}  // namespace sx_godot
