#pragma once
#include <cstddef>
#include <cstdint>
#include <vector>

namespace study {
constexpr uint32_t kInputSize = 640;
struct PreparedFrame {
    std::vector<uint8_t> rgb;
    uint32_t width = 0, height = 0, left = 0, top = 0;
    double scale = 1;
};
struct Detection {
    uint32_t classId;
    float score, x1, y1, x2, y2;
};
PreparedFrame PrepareRgba(const uint8_t* rgba, size_t bytes, uint32_t width, uint32_t height,
    uint32_t stride, uint32_t rotation);
std::vector<Detection> DecodeYolo(const float* output, size_t elements, uint32_t classes,
    uint32_t anchors, bool transposed, const PreparedFrame& frame, float threshold = .25f, float iou = .45f);
}
