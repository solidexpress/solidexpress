#pragma once
// Shared helpers for SxDocument sibling TUs. Not a Godot-facing API.

#include "sx_document.hpp"

#include <string>
#include <vector>

#include "sx/ids.hpp"

#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

namespace sx_godot {

inline std::string to_std(const godot::String& s) { return s.utf8().get_data(); }

inline godot::String to_gd(const std::string& s) { return godot::String::utf8(s.c_str()); }

inline sx::EntityId parse_id(const godot::String& s) {
    std::string t = to_std(s);
    if (t.size() > 2 && t[1] == ':' && (t[0] == 'F' || t[0] == 'E' || t[0] == 'V')) {
        t = t.substr(2);
    }
    try {
        return sx::EntityId::from_string(t);
    } catch (...) {
        return {};
    }
}

inline std::vector<sx::EntityId> parse_ids(const godot::PackedStringArray& arr) {
    std::vector<sx::EntityId> out;
    for (int i = 0; i < arr.size(); ++i) {
        auto id = parse_id(arr[i]);
        if (!id.is_null()) out.push_back(id);
    }
    return out;
}

}  // namespace sx_godot
