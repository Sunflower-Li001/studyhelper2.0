#include "rknn_backend.h"
#include <dlfcn.h>
#include <chrono>
#include <cstring>
#include <iomanip>
#include <locale>
#include <sstream>
#include <stdexcept>

namespace study {
namespace {
void Check(int result, const char* operation) { if (result != 0) throw std::runtime_error(std::string(operation) + " failed: " + std::to_string(result)); }
std::string SafeVersion(const char* value, size_t length)
{
    std::string result;
    for (size_t i = 0; i < length && value[i]; ++i) {
        const char c = value[i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '-' || c == '_' || c == ' ') result += c;
    }
    return result;
}
}

RknnSession::RknnSession(std::vector<uint8_t> model, uint32_t classes, const std::string& library)
    : classes_(classes), model_(std::move(model))
{
    if (model_.empty() || model_.size() > 96u * 1024 * 1024 || !classes || classes > 252) throw std::invalid_argument("Invalid model buffer or class count");
    library_ = dlopen(library.c_str(), RTLD_NOW | RTLD_LOCAL);
    if (!library_) throw std::runtime_error("RKNN runtime is unavailable for this OS/ABI");
    try {
#define LOAD(member, symbol) member = reinterpret_cast<decltype(member)>(dlsym(library_, symbol)); if (!member) throw std::runtime_error("RKNN runtime is missing " symbol)
        LOAD(init_, "rknn_init"); LOAD(destroy_, "rknn_destroy"); LOAD(query_, "rknn_query");
        LOAD(inputs_, "rknn_inputs_set"); LOAD(run_, "rknn_run"); LOAD(outputs_, "rknn_outputs_get"); LOAD(release_, "rknn_outputs_release");
#undef LOAD
        Check(init_(&context_, model_.data(), static_cast<uint32_t>(model_.size()), 0, nullptr), "rknn_init");
        rknn_input_output_num count{};
        Check(query_(context_, RKNN_QUERY_IN_OUT_NUM, &count, sizeof(count)), "query tensor count");
        if (count.n_input != 1 || count.n_output != 1) throw std::runtime_error("Only single-input, raw single-output YOLOv8 is supported");
        rknn_tensor_attr input{}, output{};
        Check(query_(context_, RKNN_QUERY_INPUT_ATTR, &input, sizeof(input)), "query input");
        Check(query_(context_, RKNN_QUERY_OUTPUT_ATTR, &output, sizeof(output)), "query output");
        const bool nchw = input.n_dims == 4 && input.dims[0] == 1 && input.dims[1] == 3 && input.dims[2] == 640 && input.dims[3] == 640;
        const bool nhwc = input.n_dims == 4 && input.dims[0] == 1 && input.dims[1] == 640 && input.dims[2] == 640 && input.dims[3] == 3;
        if (!nchw && !nhwc) throw std::runtime_error("Model input must be 640x640 RGB");
        if (output.n_dims != 3 || output.dims[0] != 1) throw std::runtime_error("Unsupported YOLO output rank");
        transposed_ = output.dims[2] == classes + 4;
        anchors_ = transposed_ ? output.dims[1] : output.dims[2];
        if ((!transposed_ && output.dims[1] != classes + 4) || !anchors_ || anchors_ > 20000) throw std::runtime_error("Model output classes do not match the configured labels");
        rknn_sdk_version version{};
        if (query_(context_, RKNN_QUERY_SDK_VERSION, &version, sizeof(version)) == 0) {
            apiVersion_ = SafeVersion(version.api_version, sizeof(version.api_version));
            driverVersion_ = SafeVersion(version.drv_version, sizeof(version.drv_version));
        }
    } catch (...) {
        if (context_ && destroy_) destroy_(context_);
        context_ = 0; dlclose(library_); library_ = nullptr; throw;
    }
}

RknnSession::~RknnSession()
{
    if (context_ && destroy_) destroy_(context_);
    if (library_) dlclose(library_);
}

std::string RknnSession::Description() const
{
    return "{\"backend\":\"rknn\",\"initialized\":true,\"apiVersion\":\"" + apiVersion_ + "\",\"driverVersion\":\"" + driverVersion_ + "\"}";
}

std::string RknnSession::Infer(const uint8_t* rgba, size_t bytes, uint32_t width, uint32_t height, uint32_t stride, uint32_t rotation)
{
    const auto start = std::chrono::steady_clock::now();
    auto frame = PrepareRgba(rgba, bytes, width, height, stride, rotation);
    std::lock_guard<std::mutex> lock(mutex_);
    rknn_input input{}; input.index = 0; input.buf = frame.rgb.data(); input.size = static_cast<uint32_t>(frame.rgb.size());
    input.type = RKNN_TENSOR_UINT8; input.fmt = RKNN_TENSOR_NHWC; input.pass_through = 0;
    Check(inputs_(context_, 1, &input), "rknn_inputs_set");
    Check(run_(context_, nullptr), "rknn_run");
    rknn_output output{}; output.index = 0; output.want_float = 1;
    Check(outputs_(context_, 1, &output, nullptr), "rknn_outputs_get");
    std::vector<Detection> detections;
    try {
        const size_t elements = size_t(classes_ + 4) * anchors_;
        if (!output.buf || output.size < elements * sizeof(float)) throw std::runtime_error("RKNN output buffer is smaller than its tensor shape");
        detections = DecodeYolo(static_cast<const float*>(output.buf), elements, classes_, anchors_, transposed_, frame);
    } catch (...) { release_(context_, 1, &output); throw; }
    Check(release_(context_, 1, &output), "rknn_outputs_release");
    std::ostringstream json; json.imbue(std::locale::classic()); json << std::setprecision(8);
    const double elapsed = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();
    json << "{\"backend\":\"rknn\",\"elapsedMs\":" << elapsed << ",\"detections\":[";
    for (size_t i = 0; i < detections.size(); ++i) {
        const auto& d = detections[i]; if (i) json << ',';
        json << "{\"classId\":" << d.classId << ",\"score\":" << d.score << ",\"box\":[" << d.x1 << ',' << d.y1 << ',' << d.x2 << ',' << d.y2 << "]}";
    }
    json << "]}"; return json.str();
}
}
