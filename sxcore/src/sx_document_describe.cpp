#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include "sx/describe.hpp"

using namespace godot;

namespace sx_godot {

String SxDocument::describe_model_json() const {
    return to_gd(sx::describe_document(*doc_).dump());
}

String SxDocument::describe_model_compact_json() const {
    return to_gd(sx::describe_document(*doc_, true).dump());
}

String SxDocument::describe_face_json(const String& id) const {
    return to_gd(sx::describe_face(*doc_, parse_id(id)).dump());
}

String SxDocument::describe_edge_json(const String& id) const {
    return to_gd(sx::describe_edge(*doc_, parse_id(id)).dump());
}

String SxDocument::verify_spec_json(const String& spec_json) const {
    nlohmann::json spec = nlohmann::json::object();
    if (!to_std(spec_json).empty()) {
        try {
            spec = nlohmann::json::parse(to_std(spec_json));
        } catch (...) {
            nlohmann::json err = {{"ok", false}, {"pass", false}, {"message", "invalid spec json"}};
            return to_gd(err.dump());
        }
    }
    return to_gd(sx::verify_spec(*doc_, spec).dump());
}

String SxDocument::fillet_dry_run_json(const String& body_id, const PackedStringArray& edge_ids) const {
    return to_gd(sx::fillet_dry_run(*doc_, parse_id(body_id), parse_ids(edge_ids)).dump());
}

String SxDocument::shell_dry_run_json(const String& body_id) const {
    return to_gd(sx::shell_dry_run(*doc_, parse_id(body_id)).dump());
}

}  // namespace sx_godot
