#include <catch.hpp>

#include "test_temp.hpp"

#include <miniz.h>

#include <regex>
#include <string>

#include "sx/document.hpp"
#include "sx/instances.hpp"
#include "sx/interop.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;
using sx::test::TmpFile;

namespace {

std::string model_xml(const std::string& path) {
    mz_zip_archive zip{};
    REQUIRE(mz_zip_reader_init_file(&zip, path.c_str(), 0));
    REQUIRE(mz_zip_reader_locate_file(&zip, "[Content_Types].xml", nullptr, 0) >= 0);
    REQUIRE(mz_zip_reader_locate_file(&zip, "_rels/.rels", nullptr, 0) >= 0);
    size_t sz = 0;
    void* p = mz_zip_reader_extract_file_to_heap(&zip, "3D/3dmodel.model", &sz, 0);
    REQUIRE(p != nullptr);
    std::string xml(static_cast<char*>(p), sz);
    mz_free(p);
    mz_zip_reader_end(&zip);
    return xml;
}

int count_re(const std::string& xml, const std::string& re) {
    std::regex r(re);
    return static_cast<int>(std::distance(std::sregex_iterator(xml.begin(), xml.end(), r),
                                          std::sregex_iterator()));
}

}  // namespace

TEST_CASE("multi-object 3MF: 6 objects, 3 materials, non-identity transforms",
          "[print][3mf][export]") {
    Document doc;
    doc.set_kind(Document::Kind::Assembly);
    const auto a = doc.add_body(shape::make_box(8, 8, 8), "A");
    const auto b = doc.add_body(shape::make_box(6, 6, 6), "B");
    const auto c = doc.add_body(shape::make_box(5, 5, 5), "C");
    REQUIRE(doc.set_body_material(a, "PLA"));
    REQUIRE(doc.set_body_material(b, "PETG"));
    REQUIRE(doc.set_body_material(c, "ABS"));

    auto ia1 = doc.add_instance(a, {0, 0, 0}, {0, 0, 0, 1}, "A1");
    auto ia2 = doc.add_instance(a, {20, 0, 0}, {0, 0, 0, 1}, "A2");
    auto ib1 = doc.add_instance(b, {0, 25, 0}, {0, 0, 0, 1}, "B1");
    auto ib2 = doc.add_instance(b, {20, 25, 0}, {0, 0, 0, 1}, "B2");
    auto ic1 = doc.add_instance(c, {0, 50, 0}, {0, 0, 0, 1}, "C1");
    auto ic2 = doc.add_instance(c, {20, 50, 0}, {0, 0, 0, 1}, "C2");
    REQUIRE(!ia1.is_null());
    REQUIRE(!ia2.is_null());
    REQUIRE(!ib1.is_null());
    REQUIRE(!ib2.is_null());
    REQUIRE(!ic1.is_null());
    REQUIRE(!ic2.is_null());

    TmpFile mf("sx_multi.3mf");
    std::string err;
    REQUIRE(interop::export_3mf(doc, mf.path, &err));
    CHECK(err.empty());
    const std::string xml = model_xml(mf.path);

    CHECK(xml.find("xmlns:sx=") != std::string::npos);
    CHECK(xml.find("xmlns:m=") != std::string::npos);
    CHECK(xml.find("unit=\"millimeter\"") != std::string::npos);
    CHECK(count_re(xml, "<object\\s") == 6);
    CHECK(count_re(xml, "<base\\s") == 3);
    CHECK(count_re(xml, "<m:color\\s") == 3);
    CHECK(xml.find("<basematerials") != std::string::npos);
    CHECK(xml.find("<m:colorgroup") != std::string::npos);

    bool non_identity = false;
    std::regex item_re("transform=\"([^\"]+)\"");
    for (auto it = std::sregex_iterator(xml.begin(), xml.end(), item_re); it != std::sregex_iterator();
         ++it) {
        const std::string t = (*it)[1].str();
        if (t.find("20") != std::string::npos || t.find("25") != std::string::npos ||
            t.find("50") != std::string::npos) {
            non_identity = true;
        }
        const bool ident = t.find("1 0 0 0 1 0 0 0 1 0 0 0") != std::string::npos;
        if (!ident) non_identity = true;
    }
    CHECK(non_identity);
    CHECK(xml.find("<item ") != std::string::npos);
}
