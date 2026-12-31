#define CATCH_CONFIG_MAIN
#include <catch.hpp>

#include <nlohmann/json.hpp>
#include <miniz.h>

#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

#include "sx/wasm_customizer.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/openscad_import.hpp"
#include "sx/sxp.hpp"

using nlohmann::json;

namespace {

bool zip_has(const std::string& bytes, const char* name) {
    mz_zip_archive zip{};
    if (!mz_zip_reader_init_mem(&zip, bytes.data(), bytes.size(), 0)) return false;
    const bool ok = mz_zip_reader_locate_file(&zip, name, nullptr, 0) >= 0;
    mz_zip_reader_end(&zip);
    return ok;
}

std::string sample_sxp() {
    std::size_t n = 0;
    char* p = sx_wasm_sample_sxp(&n);
    REQUIRE(p != nullptr);
    REQUIRE(n > 4);
    REQUIRE(static_cast<unsigned char>(p[0]) == 'P');
    REQUIRE(static_cast<unsigned char>(p[1]) == 'K');
    std::string s(p, n);
    sx_wasm_free(p);
    return s;
}

}  // namespace

TEST_CASE("sx_wasm_schema lists editable parameters", "[wasm][slim]") {
    const std::string sxp = sample_sxp();
    char* raw = sx_wasm_schema(reinterpret_cast<const std::uint8_t*>(sxp.data()), sxp.size());
    REQUIRE(raw != nullptr);
    json schema = json::parse(raw);
    sx_wasm_free(raw);
    REQUIRE(schema["properties"].contains("width"));
    REQUIRE(schema["properties"]["width"]["minimum"] == Approx(5));
    REQUIRE(schema["properties"]["width"]["maximum"] == Approx(80));
    REQUIRE(schema["x-sx"]["params"]["width"]["label"] == "Width");
    REQUIRE(schema["properties"].contains("lid"));
    REQUIRE(schema["properties"]["lid"].contains("enum"));
}

TEST_CASE("sx_wasm_customize_3mf writes multi-object 3mf with overrides", "[wasm][slim][3mf]") {
    const std::string sxp = sample_sxp();
    const char* ov = "{\"width\":30,\"height\":12}";
    std::uint8_t* mf = nullptr;
    std::size_t n = 0;
    char* meta_raw = nullptr;
    const int rc = sx_wasm_customize_3mf(reinterpret_cast<const std::uint8_t*>(sxp.data()),
                                         sxp.size(), ov, &mf, &n, &meta_raw);
    REQUIRE(rc == 0);
    REQUIRE(mf != nullptr);
    REQUIRE(n > 32);
    json meta = json::parse(meta_raw);
    sx_wasm_free(meta_raw);
    REQUIRE(meta["ok"] == true);
    REQUIRE(meta["body_count"].get<int>() >= 2);
    REQUIRE(meta["triangle_count"].get<int>() > 0);
    REQUIRE(meta["volume_mm3"].get<double>() == Approx(30 * 12 * 6 + 30 * 12 * 3));
    REQUIRE(meta["regen_ms"].get<double>() >= 0.0);

    std::string bytes(reinterpret_cast<char*>(mf), n);
    sx_wasm_free(mf);
    CHECK(zip_has(bytes, "[Content_Types].xml"));
    CHECK(zip_has(bytes, "_rels/.rels"));
    CHECK(zip_has(bytes, "3D/3dmodel.model"));
}

TEST_CASE("sx_wasm_customize_3mf regenerates imported If/For", "[wasm][slim][controlflow]") {
    sx::Document doc;
    const char* src = R"(
n = 3; // [1:1:8]
lid = 1; // [0, 1]
union() {
  cube([20, 20, 4]);
  if (lid) translate([0,0,4]) cube([20, 20, 2]);
  for (i = [0:n-1]) translate([i*6, 22, 0]) cube([4,4,4]);
}
)";
    auto ir = sx::import_openscad(doc, src);
    REQUIRE(ir.ok);
    std::string bytes, err;
    REQUIRE(sx::save_sxp_to_memory(doc, &bytes, &err));
    std::uint8_t* mf = nullptr;
    std::size_t n = 0;
    char* meta_raw = nullptr;
    const int rc = sx_wasm_customize_3mf(reinterpret_cast<const std::uint8_t*>(bytes.data()),
                                         bytes.size(), "{\"n\":5,\"lid\":0}", &mf, &n, &meta_raw);
    REQUIRE(rc == 0);
    json meta = json::parse(meta_raw);
    sx_wasm_free(meta_raw);
    REQUIRE(meta["ok"] == true);
    REQUIRE(meta["volume_mm3"].get<double>() > 0);
    if (mf) sx_wasm_free(mf);
}

TEST_CASE("sx_wasm_customize_3mf refuses out of bounds", "[wasm][slim]") {
    const std::string sxp = sample_sxp();
    std::uint8_t* mf = nullptr;
    std::size_t n = 0;
    char* meta_raw = nullptr;
    const int rc = sx_wasm_customize_3mf(reinterpret_cast<const std::uint8_t*>(sxp.data()),
                                         sxp.size(), "{\"width\":999}", &mf, &n, &meta_raw);
    REQUIRE(rc == 2);
    json meta = json::parse(meta_raw);
    sx_wasm_free(meta_raw);
    if (mf) sx_wasm_free(mf);
    REQUIRE(meta["ok"] == false);
}
