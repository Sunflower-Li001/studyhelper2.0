#pragma once
#include "vision_core.h"
#include "third_party/rknn/rknn_api.h"
#include <memory>
#include <mutex>
#include <string>

namespace study {
class RknnSession {
public:
    RknnSession(std::vector<uint8_t> model, uint32_t classes, const std::string& library = "librknnrt.so");
    ~RknnSession();
    RknnSession(const RknnSession&) = delete;
    RknnSession& operator=(const RknnSession&) = delete;
    std::string Infer(const uint8_t* rgba, size_t bytes, uint32_t width, uint32_t height, uint32_t stride, uint32_t rotation);
    std::string Description() const;
private:
    void* library_ = nullptr;
    rknn_context context_ = 0;
    uint32_t classes_ = 0, anchors_ = 0;
    bool transposed_ = false;
    std::mutex mutex_;
    std::vector<uint8_t> model_;
    std::string apiVersion_, driverVersion_;
    decltype(&rknn_init) init_ = nullptr;
    decltype(&rknn_destroy) destroy_ = nullptr;
    decltype(&rknn_query) query_ = nullptr;
    decltype(&rknn_inputs_set) inputs_ = nullptr;
    decltype(&rknn_run) run_ = nullptr;
    decltype(&rknn_outputs_get) outputs_ = nullptr;
    decltype(&rknn_outputs_release) release_ = nullptr;
};
}
