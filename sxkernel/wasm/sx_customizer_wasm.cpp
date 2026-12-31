#include "sx/wasm_customizer.hpp"

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/parameters.hpp"
#include "sx/sxp.hpp"
#include "sx/variables.hpp"

#include <nlohmann/json.hpp>

#include <chrono>
#include <cstring>
#include <cstdlib>
#include <miniz.h>
#include <string>

#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#define SX_KEEP EMSCRIPTEN_KEEPALIVE
#else
#define SX_KEEP
#endif

using nlohmann::json;
using sx::Document;
using sx::Feature;
using sx::FeatureType;
using sx::VariableMeta;

namespace {

char* dup_str(const std::string& s) {
    char* p = static_cast<char*>(std::malloc(s.size() + 1));
    if (!p) return nullptr;
    std::memcpy(p, s.c_str(), s.size() + 1);
    return p;
}

json fail_json(const char* code, const std::string& message) {
    return {{"ok", false}, {"code", code}, {"message", message}, {"error", message},
            {"body_count", 0}, {"triangle_count", 0}, {"volume_mm3", 0.0}, {"regen_ms", 0.0}};
}

int count_needle(const std::string& hay, const char* needle) {
    int n = 0;
    const size_t m = std::strlen(needle);
    size_t pos = 0;
    while ((pos = hay.find(needle, pos)) != std::string::npos) {
        ++n;
        pos += m;
    }
    return n;
}

bool unzip_model_xml(const std::string& mf, std::string* xml) {
    mz_zip_archive zip{};
    if (!mz_zip_reader_init_mem(&zip, mf.data(), mf.size(), 0)) return false;
    size_t sz = 0;
    void* p = mz_zip_reader_extract_file_to_heap(&zip, "3D/3dmodel.model", &sz, 0);
    mz_zip_reader_end(&zip);
    if (!p) return false;
    xml->assign(static_cast<char*>(p), sz);
    mz_free(p);
    return true;
}

bool make_sample_doc(Document& doc, std::string* err) {
    auto& vars = doc.graph().variables();
    vars.set("width", "20");
    vars.set("height", "10");
    vars.set("lid", "1");
    VariableMeta w;
    w.label = "Width";
    w.unit = "mm";
    w.group = "Size";
    w.min = 5;
    w.max = 80;
    w.step = 0.5;
    vars.set_meta("width", w);
    VariableMeta h;
    h.label = "Height";
    h.unit = "mm";
    h.group = "Size";
    h.min = 4;
    h.max = 40;
    h.step = 0.5;
    vars.set_meta("height", h);
    VariableMeta lid;
    lid.label = "Lid";
    lid.group = "Options";
    lid.choices = json::array({0, 1});
    vars.set_meta("lid", lid);

    Feature base;
    base.type = FeatureType::Primitive;
    base.name = "Base";
    base.params = {{"kind", "box"}, {"a", "=width"}, {"b", "=height"}, {"c", 6}};
    doc.graph().add(std::move(base));

    Feature cap;
    cap.type = FeatureType::Primitive;
    cap.name = "Cap";
    cap.params = {{"kind", "box"},
                  {"a", "=width"},
                  {"b", "=height"},
                  {"c", 3},
                  {"origin", json::array({0, 0, 8})}};
    doc.graph().add(std::move(cap));

    return doc.graph().regenerate(doc, err);
}

}  // namespace

extern "C" {

SX_KEEP void sx_wasm_free(void* p) { std::free(p); }

SX_KEEP char* sx_wasm_schema(const std::uint8_t* sxp, std::size_t n) {
    try {
        Document doc;
        std::string err;
        if (!sx::load_sxp_from_memory(doc, sxp, n, &err))
            return dup_str(fail_json("load.failed", err).dump());
        return dup_str(sx::emit_customize_schema(doc).dump());
    } catch (const std::exception& e) {
        return dup_str(fail_json("schema.failed", e.what()).dump());
    }
}

SX_KEEP int sx_wasm_customize_3mf(const std::uint8_t* sxp, std::size_t n, const char* overrides_json,
                                  std::uint8_t** out_3mf, std::size_t* out_n, char** out_meta) {
    if (out_3mf) *out_3mf = nullptr;
    if (out_n) *out_n = 0;
    auto set_meta = [&](const json& j) {
        if (out_meta) *out_meta = dup_str(j.dump());
    };
    try {
        Document doc;
        std::string err;
        if (!sx::load_sxp_from_memory(doc, sxp, n, &err)) {
            set_meta(fail_json("load.failed", err));
            return 3;
        }
        json params = json::object();
        if (overrides_json && overrides_json[0]) {
            params = json::parse(overrides_json);
        }
        const auto t0 = std::chrono::steady_clock::now();
        auto rendered = sx::customize_render(doc, params, "");
        std::string mf;
        if (rendered.exit_code == 0) {
            if (!sx::interop::export_3mf_bytes(doc, &mf, &err)) {
                set_meta(fail_json("export.failed", err));
                return 3;
            }
        }
        const auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() -
                                                                  t0)
                            .count();
        json meta = rendered.json;
        meta["ok"] = rendered.exit_code == 0;
        if (!meta.contains("error")) meta["error"] = rendered.exit_code == 0 ? "" : rendered.json.value("message", "");
        meta["regen_ms"] = ms;
        meta["body_count"] = 0;
        meta["triangle_count"] = 0;
        if (!mf.empty()) {
            std::string xml;
            if (unzip_model_xml(mf, &xml)) {
                meta["body_count"] = count_needle(xml, "<object");
                meta["triangle_count"] = count_needle(xml, "<triangle ");
            }
            if (out_3mf && out_n) {
                auto* p = static_cast<std::uint8_t*>(std::malloc(mf.size()));
                if (!p) {
                    set_meta(fail_json("export.failed", "out of memory"));
                    return 3;
                }
                std::memcpy(p, mf.data(), mf.size());
                *out_3mf = p;
                *out_n = mf.size();
            }
        }
        set_meta(meta);
        return rendered.exit_code;
    } catch (const std::exception& e) {
        set_meta(fail_json("customize.failed", e.what()));
        return 3;
    }
}

SX_KEEP char* sx_wasm_sample_sxp(std::size_t* out_n) {
    try {
        std::string err;
        Document doc;
        if (!make_sample_doc(doc, &err) || doc.body_ids().empty()) {
            if (out_n) *out_n = 0;
            return nullptr;
        }
        std::string bytes;
        if (!sx::save_sxp_to_memory(doc, &bytes, &err)) {
            if (out_n) *out_n = 0;
            return nullptr;
        }
        auto* p = static_cast<char*>(std::malloc(bytes.size()));
        if (!p) {
            if (out_n) *out_n = 0;
            return nullptr;
        }
        std::memcpy(p, bytes.data(), bytes.size());
        if (out_n) *out_n = bytes.size();
        return p;
    } catch (...) {
        if (out_n) *out_n = 0;
        return nullptr;
    }
}

}  // extern "C"
