#include <catch.hpp>

#include "sx/custom_feature.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;
using nlohmann::json;

static json sample_feature() {
    return json{
        {"schema", "sx_custom_feature_v1"},
        {"id", "chamfered_mounting_boss"},
        {"name", "Chamfered mounting boss"},
        {"category", "general"},
        {"version", "1"},
        {"description", "Boss plus chamfer"},
        {"tags", json::array({"boss", "chamfer"})},
        {"params",
         json::array({json{{"name", "diameter"}, {"kind", "length"}, {"unit", "mm"}, {"default", 12.0}},
                      json{{"name", "height"}, {"kind", "length"}, {"unit", "mm"}, {"default", 8.0}},
                      json{{"name", "chamfer"}, {"kind", "length"}, {"unit", "mm"}, {"default", 0.5}}})},
        {"inputs", json::array()},
        {"steps",
         json::array({json{{"cmd", "sketch.start"}, {"args", json{{"plane", "Top"}}}},
                      json{{"cmd", "sketch.circle"},
                           {"args", json{{"center", json::array({0, 0})},
                                         {"diameter", "$param.diameter"}}}},
                      json{{"cmd", "feature.press_pull"},
                           {"args", json{{"distance", "$param.height"}, {"op", "fuse"}}}},
                      json{{"cmd", "feature.chamfer"},
                           {"args", json{{"distance", "$param.chamfer"},
                                         {"selector", "top edges"}}}}})}};
}

TEST_CASE("custom feature schema validates and dumps deterministically",
          "[custom_feature][determinism]") {
    auto j = sample_feature();
    auto err = validate_custom_feature(j);
    REQUIRE(err.ok);
    const std::string a = dump_custom_feature(j);
    auto parsed = nlohmann::json::parse(a);
    const std::string b = dump_custom_feature(parsed);
    CHECK(a == b);
    CustomFeatureError pe;
    auto def = parse_custom_feature(j, &pe);
    REQUIRE(pe.ok);
    CHECK(def.id == "chamfered_mounting_boss");
    CHECK(def.params.size() == 3);
    CHECK(def.steps.size() == 4);
    const std::string c = dump_custom_feature(def);
    CHECK(c == dump_custom_feature(nlohmann::json::parse(c)));
}

TEST_CASE("custom feature rejects unknown param refs", "[custom_feature]") {
    auto j = sample_feature();
    j["steps"][1]["args"]["diameter"] = "$param.nope";
    auto err = validate_custom_feature(j);
    REQUIRE_FALSE(err.ok);
    CHECK(err.code == "param.unknown");
    CHECK(err.arg == "nope");
}

TEST_CASE("custom feature rejects missing required input refs", "[custom_feature]") {
    auto j = sample_feature();
    j["steps"][3]["args"]["selector"] = "$input.face";
    auto err = validate_custom_feature(j);
    REQUIRE_FALSE(err.ok);
    CHECK(err.code == "input.required");
}

TEST_CASE("custom feature rejects malformed expressions", "[custom_feature]") {
    json j = sample_feature();
    j["steps"][2]["args"]["distance"] = "$param.height + (";
    auto err = validate_custom_feature(j);
    REQUIRE_FALSE(err.ok);
    CHECK(err.code == "expr.invalid");
}

TEST_CASE("custom feature substitutes params profile and expressions", "[custom_feature]") {
    json steps = json::array(
        {json{{"cmd", "feature.chamfer"},
              {"args", json{{"distance", "$param.width + 2 * $profile.slide"}}}}});
    json params = {{"width", 10.0}};
    json profile = {{"slide", 0.2}, {"press", 0.025}, {"snug", 0.1}, {"free", 0.3}};
    CustomFeatureError err;
    auto out = substitute_custom_refs(steps, params, json::object(), profile, &err);
    REQUIRE(err.ok);
    REQUIRE(out[0]["args"]["distance"].is_number());
    CHECK(out[0]["args"]["distance"].get<double>() == Approx(10.4));
}

TEST_CASE("custom feature marker is a no-op UserFeature on regenerate", "[custom_feature]") {
    Document doc;
    Feature prim;
    prim.type = FeatureType::Primitive;
    prim.params = {{"kind", "box"}, {"a", 40.0}, {"b", 40.0}, {"c", 20.0}};
    REQUIRE_FALSE(doc.graph().add(std::move(prim)).is_null());
    REQUIRE(doc.graph().regenerate(doc));
    std::string err;
    auto id = add_custom_feature_marker(doc, sample_feature(), json{{"height", 8.0}}, &err);
    REQUIRE(err.empty());
    REQUIRE_FALSE(id.is_null());
    const Feature* f = doc.graph().feature(id);
    REQUIRE(f != nullptr);
    CHECK(f->params.value("schema", "") == kCustomFeatureSchema);
    CHECK(doc.graph().regenerate(doc, &err));
}

TEST_CASE("placeholder custom feature is valid with empty steps", "[custom_feature]") {
    json j = {{"schema", "sx_custom_feature_v1"},
              {"id", "print_in_place_hinge"},
              {"name", "Print-in-place hinge"},
              {"category", "hinges"},
              {"version", "1"},
              {"description", "R13 slot"},
              {"tags", json::array()},
              {"params", json::array()},
              {"inputs", json::array()},
              {"steps", json::array()},
              {"placeholder", true}};
    auto err = validate_custom_feature(j);
    CHECK(err.ok);
}
