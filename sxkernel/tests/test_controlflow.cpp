#include <catch.hpp>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/ids.hpp"
#include "sx/parameters.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sxp.hpp"
#include "sx/variables.hpp"

#include <nlohmann/json.hpp>

#include <limits>

using namespace sx;
using nlohmann::json;

TEST_CASE("if_block takes then vs else by formula", "[controlflow][features]") {
    Document doc;
    doc.graph().variables().set("lid", "1");
    Feature iff;
    iff.type = FeatureType::IfBlock;
    iff.name = "Lid?";
    iff.params = {
        {"condition", "=lid"},
        {"then_steps",
         json::array({json{{"type", "primitive"},
                           {"name", "Lid"},
                           {"params", json{{"kind", "box"}, {"a", 10}, {"b", 10}, {"c", 4}}}}})},
        {"else_steps",
         json::array({json{{"type", "primitive"},
                           {"name", "NoLid"},
                           {"params", json{{"kind", "box"}, {"a", 4}, {"b", 4}, {"c", 4}}}}})},
    };
    auto fid = doc.graph().add(std::move(iff));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    const Feature* f = doc.graph().feature(fid);
    REQUIRE(f);
    REQUIRE(f->params.value("last_branch", "") == "then");
    REQUIRE(doc.body(f->output_body));
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) == Approx(400.0));

    doc.graph().variables().set("lid", "0");
    REQUIRE(doc.graph().regenerate(doc, &err));
    f = doc.graph().feature(fid);
    REQUIRE(f->params.value("last_branch", "") == "else");
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) == Approx(64.0));
}

TEST_CASE("for_block union binds loop var in child formulas", "[controlflow][features]") {
    Document doc;
    doc.graph().variables().set("n", "3");
    doc.graph().variables().set("pitch", "10");
    Feature loop;
    loop.type = FeatureType::ForBlock;
    loop.name = "Vents";
    loop.params = {
        {"var", "i"},
        {"start", 0},
        {"step", 1},
        {"end", "=n-1"},
        {"combine", "union"},
        {"steps", json::array({json{{"type", "primitive"},
                                    {"name", "Peg"},
                                    {"params", json{{"kind", "box"},
                                                    {"a", 2},
                                                    {"b", 2},
                                                    {"c", 2},
                                                    {"origin", json::array({"=i * pitch", 0, 0})}}}}})},
    };
    auto fid = doc.graph().add(std::move(loop));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    const Feature* f = doc.graph().feature(fid);
    REQUIRE(f);
    REQUIRE(f->params.value("last_iterations", 0) == 3);
    REQUIRE(doc.body(f->output_body));
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) == Approx(3 * 8.0));

    doc.graph().variables().set("n", "5");
    REQUIRE(doc.graph().regenerate(doc, &err));
    f = doc.graph().feature(fid);
    REQUIRE(f->params.value("last_iterations", 0) == 5);
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) == Approx(5 * 8.0));
}

TEST_CASE("for_block hard cap 1000", "[controlflow][features]") {
    Document doc;
    Feature loop;
    loop.type = FeatureType::ForBlock;
    loop.params = {
        {"var", "i"},
        {"start", 0},
        {"step", 1},
        {"end", 5000},
        {"combine", "union"},
        {"steps", json::array({json{{"type", "primitive"},
                                    {"params", json{{"kind", "box"}, {"a", 1}, {"b", 1}, {"c", 1}}}}})},
    };
    doc.graph().add(std::move(loop));
    std::string err;
    REQUIRE_FALSE(doc.graph().regenerate(doc, &err));
    REQUIRE(err.find("1000") != std::string::npos);
}

TEST_CASE("if/for round-trip .sxp json", "[controlflow][features][sxp]") {
    Document doc;
    doc.graph().variables().set("k", "2");
    Feature loop;
    loop.type = FeatureType::ForBlock;
    loop.name = "Loop";
    loop.params = {
        {"var", "i"},
        {"start", 0},
        {"step", 1},
        {"end", 1},
        {"combine", "union"},
        {"steps", json::array({json{{"type", "primitive"},
                                    {"params", json{{"kind", "box"}, {"a", 3}, {"b", 3}, {"c", 3}}}}})},
    };
    doc.graph().add(std::move(loop));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    auto j = doc.graph().to_json();
    auto g2 = FeatureGraph::from_json(j);
    REQUIRE(g2.timeline().size() == 1);
    REQUIRE(g2.timeline()[0].type == FeatureType::ForBlock);
    REQUIRE(g2.timeline()[0].params["var"] == "i");
}

TEST_CASE("scoped ids are deterministic", "[controlflow][ids]") {
    auto a = EntityId::from_key("loop#0/child");
    auto b = EntityId::from_key("loop#0/child");
    auto c = EntityId::from_key("loop#1/child");
    REQUIRE(a == b);
    REQUIRE(a != c);
    auto d = EntityId::from_string("aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee#3/ffff");
    REQUIRE_FALSE(d.is_null());
}

TEST_CASE("comparisons and trig evaluate in P30c", "[controlflow][exact_value]") {
    REQUIRE(eval_expression("1 < 2", {}) == Approx(1.0));
    REQUIRE(eval_expression("3 == 3", {}) == Approx(1.0));
    REQUIRE(eval_expression("lid ? 10 : 1", {{"lid", 1}}) == Approx(10.0));
    REQUIRE(eval_expression("lid ? 10 : 1", {{"lid", 0}}) == Approx(1.0));
    REQUIRE(eval_expression("sin(90)", {}) == Approx(1.0).margin(1e-9));
    REQUIRE(eval_expression("min(3,1,2)", {}) == Approx(1.0));
    REQUIRE(eval_expression("true && false", {}) == Approx(0.0));
    REQUIRE(eval_expression("!(0)", {}) == Approx(1.0));
    REQUIRE(eval_expression("!(1)", {}) == Approx(0.0));
    REQUIRE(eval_expression("undef == undef", {}) == Approx(1.0));
    REQUIRE(eval_expression("5 == undef", {}) == Approx(0.0));
    REQUIRE(eval_expression("!(lid) || undef", {{"lid", 0}}) == Approx(1.0));
    REQUIRE(eval_expression("(opt == undef && w > 10) ? 12 : 4",
                            {{"opt", std::numeric_limits<double>::quiet_NaN()}, {"w", 20}}) ==
            Approx(12.0));
}

TEST_CASE("for_block cut_compound coplanar iterations", "[controlflow][features][f18]") {
    Document doc;
    Feature loop;
    loop.type = FeatureType::ForBlock;
    loop.name = "Cuts";
    loop.params = {
        {"var", "i"},
        {"start", 0},
        {"step", 1},
        {"end", 1},
        {"combine", "cut_compound"},
        {"steps",
         json::array({json{{"type", "primitive"},
                           {"params",
                            json{{"kind", "box"},
                                 {"a", 12},
                                 {"b", 10},
                                 {"c", 4},
                                 {"origin", json::array({"=i * 8", 0, 0})}}}}})},
    };
    auto fid = doc.graph().add(std::move(loop));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    const Feature* f = doc.graph().feature(fid);
    REQUIRE(f);
    REQUIRE(doc.body(f->output_body));
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) > 1.0);
}

TEST_CASE("for_block cut_compound skips a non-intersecting tool", "[controlflow][features][f14b5]") {
    Document doc;
    Feature loop;
    loop.type = FeatureType::ForBlock;
    loop.name = "CutsSkip";
    loop.params = {
        {"var", "i"},
        {"start", 0},
        {"step", 1},
        {"end", 2},
        {"combine", "cut_compound"},
        {"steps",
         json::array({json{{"type", "primitive"},
                           {"params",
                            json{{"kind", "box"},
                                 {"a", 12},
                                 {"b", 10},
                                 {"c", 4},
                                 {"origin", json::array({"=i == 2 ? 100 : i * 6", 0, 0})}}}}})},
    };
    auto fid = doc.graph().add(std::move(loop));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    INFO(err);
    const Feature* f = doc.graph().feature(fid);
    REQUIRE(f);
    REQUIRE(doc.body(f->output_body));
    const double vol = shape::volume(doc.body(f->output_body)->shape);
    // i=0 stock 12x10x4 minus overlapping i=1 box; i=2 misses and is skipped.
    REQUIRE(vol > 1.0);
    REQUIRE(vol < 12.0 * 10.0 * 4.0 - 1.0);
}
