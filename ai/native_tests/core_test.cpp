#include "vision_core.h"
#include "rknn_backend.h"
#include <cassert>
#include <cmath>
#include <dlfcn.h>
#include <iostream>
#include <limits>
#include <string>
#include <vector>

template<class Function> void Throws(Function function)
{
    bool thrown = false; try { function(); } catch (const std::exception&) { thrown = true; } assert(thrown);
}
int main(int argc, char** argv)
{
    assert(argc == 2); const std::string library = argv[1];
    std::vector<uint8_t> rgba(1280 * 720 * 4, 0);
    for (size_t i = 0; i < rgba.size(); i += 4) { rgba[i] = 255; rgba[i + 3] = 255; }
    auto prepared = study::PrepareRgba(rgba.data(), rgba.size(), 1280, 720, 1280 * 4, 0);
    assert(prepared.scale == .5 && prepared.top == 140 && prepared.left == 0);
    assert(prepared.rgb[0] == 114 && prepared.rgb[(320 * 640 + 320) * 3] == 255);
    auto rotated = study::PrepareRgba(rgba.data(), rgba.size(), 1280, 720, 1280 * 4, 90);
    assert(rotated.width == 720 && rotated.height == 1280 && rotated.left == 140);
    Throws([&] { study::PrepareRgba(rgba.data(), 10, 1280, 720, 1280 * 4, 0); });
    Throws([&] { study::PrepareRgba(rgba.data(), rgba.size(), 1280, 720, 1280 * 4, 45); });

    std::vector<float> output(11 * 3, 0);
    for (int n = 0; n < 3; ++n) { output[n] = 320; output[3 + n] = 320; output[6 + n] = 100; output[9 + n] = 100; }
    output[18] = .9f; output[19] = .8f; output[17] = .85f;
    auto detections = study::DecodeYolo(output.data(), output.size(), 7, 3, false, prepared);
    assert(detections.size() == 2 && detections[0].classId == 2 && detections[0].x1 == 540 && detections[0].y1 == 260);
    output[18] = std::numeric_limits<float>::quiet_NaN();
    Throws([&] { study::DecodeYolo(output.data(), output.size(), 7, 3, false, prepared); });
    Throws([&] { study::RknnSession unavailable({1}, 7, "/no-such-runtime.so"); });

    void* fixture = dlopen(library.c_str(), RTLD_NOW); assert(fixture);
    auto releases = reinterpret_cast<uint32_t(*)()>(dlsym(fixture, "test_release_count"));
    auto destroys = reinterpret_cast<uint32_t(*)()>(dlsym(fixture, "test_destroy_count")); assert(releases && destroys);
    const uint32_t before = destroys();
    {
        study::RknnSession session({1}, 7, library);
        assert(session.Description().find("TEST-FIXTURE-NOT-NPU") != std::string::npos);
        const std::string result = session.Infer(rgba.data(), rgba.size(), 1280, 720, 1280 * 4, 0);
        assert(result.find("\"classId\":2") != std::string::npos && releases() == 1);
    }
    assert(destroys() == before + 1);
    for (uint8_t mode : {2, 5, 6, 8}) Throws([&] { study::RknnSession invalid({mode}, 7, library); });
    for (uint8_t mode : {3, 4, 7}) {
        study::RknnSession invalid({mode}, 7, library); const uint32_t previous = releases();
        Throws([&] { invalid.Infer(rgba.data(), rgba.size(), 1280, 720, 1280 * 4, 0); });
        if (mode != 3) assert(releases() == previous + 1);
    }
    dlclose(fixture);
    std::cout << "Native core: geometry, rotation, output validation, NMS, ABI contract and SDK cleanup passed (test fixture; no NPU).\n";
}
