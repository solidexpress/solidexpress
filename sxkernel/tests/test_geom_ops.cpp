#include <catch.hpp>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"

#include <nlohmann/json.hpp>

using namespace sx;
using nlohmann::json;

TEST_CASE("transform translates a box", "[geom][features]") {
    Document doc;
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", 10}, {"b", 10}, {"c", 10}};
    auto bid = doc.graph().add(std::move(box));
    Feature xf;
    xf.type = FeatureType::Transform;
    xf.params = {{"target", bid.str()},
                 {"matrix", json::array({1, 0, 0, 5, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1})},
                 {"consume", false}};
    auto fid = doc.graph().add(std::move(xf));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    const Feature* f = doc.graph().feature(fid);
    REQUIRE(f);
    REQUIRE(doc.body(f->output_body));
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) == Approx(1000.0));
}

TEST_CASE("polyhedron tetrahedron is a solid", "[geom][features]") {
    Document doc;
    Feature p;
    p.type = FeatureType::Polyhedron;
    p.params = {{"vertices", json::array({json::array({0, 0, 0}), json::array({10, 0, 0}),
                                          json::array({0, 10, 0}), json::array({0, 0, 10})})},
                {"faces", json::array({json::array({0, 1, 2}), json::array({0, 1, 3}),
                                      json::array({0, 2, 3}), json::array({1, 2, 3})})}};
    auto fid = doc.graph().add(std::move(p));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    const Feature* f = doc.graph().feature(fid);
    REQUIRE(doc.body(f->output_body));
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) == Approx(1000.0 / 6.0).margin(1.0));
}

TEST_CASE("hull 3d of two boxes covers both", "[geom][features]") {
    Document doc;
    Feature a;
    a.type = FeatureType::Primitive;
    a.params = {{"kind", "box"}, {"a", 4}, {"b", 4}, {"c", 4}};
    auto aid = doc.graph().add(std::move(a));
    Feature b;
    b.type = FeatureType::Primitive;
    b.params = {{"kind", "box"},
                {"a", 4},
                {"b", 4},
                {"c", 4},
                {"origin", json::array({20, 0, 0})}};
    auto bid = doc.graph().add(std::move(b));
    Feature h;
    h.type = FeatureType::Hull;
    h.params = {{"dim", "3d"}, {"targets", json::array({aid.str(), bid.str()})}};
    auto hid = doc.graph().add(std::move(h));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    const Feature* f = doc.graph().feature(hid);
    REQUIRE(doc.body(f->output_body));
    REQUIRE(shape::volume(doc.body(f->output_body)->shape) > 4 * 4 * 4 * 2);
}

TEST_CASE("compound boolean tools array cuts two holes", "[geom][boolean]") {
    Document doc;
    Feature base;
    base.type = FeatureType::Primitive;
    base.params = {{"kind", "box"}, {"a", 20}, {"b", 20}, {"c", 10}};
    auto base_id = doc.graph().add(std::move(base));
    Feature t1;
    t1.type = FeatureType::Primitive;
    t1.params = {{"kind", "box"},
                 {"a", 4},
                 {"b", 4},
                 {"c", 12},
                 {"origin", json::array({2, 2, -1})}};
    auto t1id = doc.graph().add(std::move(t1));
    Feature t2;
    t2.type = FeatureType::Primitive;
    t2.params = {{"kind", "box"},
                 {"a", 4},
                 {"b", 4},
                 {"c", 12},
                 {"origin", json::array({12, 12, -1})}};
    auto t2id = doc.graph().add(std::move(t2));
    Feature cut;
    cut.type = FeatureType::Boolean;
    cut.params = {{"op", "cut"},
                  {"target", base_id.str()},
                  {"tools", json::array({t1id.str(), t2id.str()})}};
    doc.graph().add(std::move(cut));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    const Feature* bf = doc.graph().feature(base_id);
    REQUIRE(bf);
    const Body* body = doc.body(bf->output_body);
    REQUIRE(body);
    REQUIRE(shape::volume(body->shape) == Approx(20 * 20 * 10 - 2 * 4 * 4 * 10).margin(20));
}
