#include "vision_core.h"
#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace study {
namespace {
uint32_t RoundEven(double value)
{
    const auto whole = static_cast<uint32_t>(std::floor(value));
    const double fraction = value - whole;
    return whole + (fraction > .5 || (fraction == .5 && (whole & 1)) ? 1 : 0);
}
struct Weight { uint32_t index; double value; };
std::vector<std::vector<Weight>> Weights(uint32_t source, uint32_t target)
{
    std::vector<std::vector<Weight>> result(target);
    const double ratio = double(source) / target, support = std::max(1., ratio);
    for (uint32_t i = 0; i < target; ++i) {
        const double center = (i + .5) * ratio;
        const int first = std::max(0, static_cast<int>(std::floor(center - support)));
        const int last = std::min(static_cast<int>(source) - 1, static_cast<int>(std::ceil(center + support)));
        double total = 0;
        for (int j = first; j <= last; ++j) {
            const double weight = std::max(0., 1 - std::abs(j + .5 - center) / support);
            if (weight > 0) { result[i].push_back({static_cast<uint32_t>(j), weight}); total += weight; }
        }
        for (auto& weight : result[i]) weight.value /= total;
    }
    return result;
}
float Overlap(const Detection& a, const Detection& b)
{
    const float intersection = std::max(0.f, std::min(a.x2, b.x2) - std::max(a.x1, b.x1))
        * std::max(0.f, std::min(a.y2, b.y2) - std::max(a.y1, b.y1));
    const float area = (a.x2 - a.x1) * (a.y2 - a.y1) + (b.x2 - b.x1) * (b.y2 - b.y1);
    return intersection / std::max(1e-9f, area - intersection);
}
}

PreparedFrame PrepareRgba(const uint8_t* rgba, size_t bytes, uint32_t width, uint32_t height,
    uint32_t stride, uint32_t rotation)
{
    if (!rgba || !width || !height || width > 4096 || height > 4096 || stride < width * 4
        || stride > width * 4 + 4096 || size_t(stride) * height > 64u * 1024 * 1024
        || bytes < size_t(stride) * height || rotation > 270 || rotation % 90) {
        throw std::invalid_argument("Invalid RGBA geometry, stride or rotation");
    }
    PreparedFrame result;
    result.width = rotation % 180 ? height : width;
    result.height = rotation % 180 ? width : height;
    result.scale = std::min(double(kInputSize) / result.width, double(kInputSize) / result.height);
    const uint32_t resizedWidth = std::clamp(RoundEven(result.width * result.scale), 1u, kInputSize);
    const uint32_t resizedHeight = std::clamp(RoundEven(result.height * result.scale), 1u, kInputSize);
    result.left = (kInputSize - resizedWidth) / 2;
    result.top = (kInputSize - resizedHeight) / 2;
    result.rgb.assign(kInputSize * kInputSize * 3, 114);
    const auto horizontal = Weights(result.width, resizedWidth), vertical = Weights(result.height, resizedHeight);
    std::vector<uint8_t> intermediate(size_t(result.height) * resizedWidth * 3);
    const auto pixel = [&](uint32_t x, uint32_t y, uint32_t channel) {
        uint32_t sx = x, sy = y;
        if (rotation == 90) { sx = y; sy = height - 1 - x; }
        else if (rotation == 180) { sx = width - 1 - x; sy = height - 1 - y; }
        else if (rotation == 270) { sx = width - 1 - y; sy = x; }
        return rgba[size_t(sy) * stride + sx * 4 + channel];
    };
    for (uint32_t y = 0; y < result.height; ++y) for (uint32_t x = 0; x < resizedWidth; ++x) {
        for (uint32_t c = 0; c < 3; ++c) {
            double value = 0;
            for (const auto& weight : horizontal[x]) value += pixel(weight.index, y, c) * weight.value;
            intermediate[(size_t(y) * resizedWidth + x) * 3 + c] = static_cast<uint8_t>(std::clamp(std::lround(value), 0l, 255l));
        }
    }
    for (uint32_t y = 0; y < resizedHeight; ++y) for (uint32_t x = 0; x < resizedWidth; ++x) {
        for (uint32_t c = 0; c < 3; ++c) {
            double value = 0;
            for (const auto& weight : vertical[y]) value += intermediate[(size_t(weight.index) * resizedWidth + x) * 3 + c] * weight.value;
            result.rgb[((size_t(y + result.top) * kInputSize) + x + result.left) * 3 + c]
                = static_cast<uint8_t>(std::clamp(std::lround(value), 0l, 255l));
        }
    }
    return result;
}

std::vector<Detection> DecodeYolo(const float* output, size_t elements, uint32_t classes,
    uint32_t anchors, bool transposed, const PreparedFrame& frame, float threshold, float iou)
{
    if (!output || !classes || classes > 252 || !anchors || anchors > 20000
        || elements != size_t(classes + 4) * anchors || !frame.width || !frame.height
        || !std::isfinite(frame.scale) || frame.scale <= 0 || !(threshold > 0 && threshold < 1) || !(iou > 0 && iou < 1)) {
        throw std::invalid_argument("Unsupported YOLO output contract");
    }
    const auto at = [&](uint32_t row, uint32_t anchor) { return output[transposed ? size_t(anchor) * (classes + 4) + row : size_t(row) * anchors + anchor]; };
    std::vector<Detection> candidates;
    for (uint32_t n = 0; n < anchors; ++n) {
        for (uint32_t r = 0; r < classes + 4; ++r) {
            const float value = at(r, n);
            if (!std::isfinite(value) || (r >= 4 && (value < 0 || value > 1)) || (r < 4 && std::abs(value) > 1e6f)) {
                throw std::invalid_argument("Non-finite or incorrectly dequantized YOLO output");
            }
        }
        uint32_t label = 0;
        for (uint32_t c = 1; c < classes; ++c) if (at(c + 4, n) > at(label + 4, n)) label = c;
        const float score = at(label + 4, n), w = at(2, n), h = at(3, n);
        if (score < threshold || w <= 0 || h <= 0) continue;
        candidates.push_back({label, score, at(0, n) - w / 2, at(1, n) - h / 2, at(0, n) + w / 2, at(1, n) + h / 2});
    }
    std::stable_sort(candidates.begin(), candidates.end(), [](const Detection& a, const Detection& b) { return a.score > b.score; });
    if (candidates.size() > 500) candidates.resize(500);
    std::vector<Detection> kept;
    for (auto box : candidates) {
        bool suppress = false;
        for (const auto& previous : kept) if (previous.classId == box.classId && Overlap(previous, box) > iou) { suppress = true; break; }
        if (suppress) continue;
        kept.push_back(box);
        if (kept.size() >= 100) break;
    }
    std::vector<Detection> result;
    for (auto box : kept) {
        box.x1 = std::clamp(float((box.x1 - frame.left) / frame.scale), 0.f, float(frame.width));
        box.x2 = std::clamp(float((box.x2 - frame.left) / frame.scale), 0.f, float(frame.width));
        box.y1 = std::clamp(float((box.y1 - frame.top) / frame.scale), 0.f, float(frame.height));
        box.y2 = std::clamp(float((box.y2 - frame.top) / frame.scale), 0.f, float(frame.height));
        if (box.x2 > box.x1 && box.y2 > box.y1) result.push_back(box);
    }
    return result;
}
}
