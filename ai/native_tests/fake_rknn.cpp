// Test fixture only. Never package this library in a HAP or use it as a device runtime.
#include "rknn_api.h"
#include <algorithm>
#include <chrono>
#include <cstring>
#include <map>
#include <mutex>
#include <thread>
#include <vector>

namespace {
std::mutex mutex;
std::map<rknn_context, uint8_t> contexts;
rknn_context nextContext = 0;
uint32_t releases = 0, destroys = 0;
}
extern "C" uint32_t test_release_count() { return releases; }
extern "C" uint32_t test_destroy_count() { return destroys; }
extern "C" int rknn_init(rknn_context* context, void* model, uint32_t size, uint32_t, rknn_init_extend*)
{
    if (!model || !size) return -6;
    const uint8_t mode = *static_cast<uint8_t*>(model);
    if (mode == 8) return -6;
    if (mode == 9) std::this_thread::sleep_for(std::chrono::milliseconds(100));
    std::lock_guard<std::mutex> lock(mutex); *context = ++nextContext; contexts[*context] = mode; return 0;
}
extern "C" int rknn_destroy(rknn_context context)
{
    std::lock_guard<std::mutex> lock(mutex);
    if (contexts.erase(context) != 1) return -7;
    destroys++; return 0;
}
extern "C" int rknn_query(rknn_context context, rknn_query_cmd command, void* info, uint32_t)
{
    std::lock_guard<std::mutex> lock(mutex); if (!contexts.count(context)) return -7;
    const uint8_t mode = contexts[context];
    if (command == RKNN_QUERY_IN_OUT_NUM) { auto* count = static_cast<rknn_input_output_num*>(info); count->n_input = 1; count->n_output = mode == 5 ? 2 : 1; }
    else if (command == RKNN_QUERY_INPUT_ATTR) { auto* attr = static_cast<rknn_tensor_attr*>(info); attr->n_dims = 4; attr->dims[0] = 1; attr->dims[1] = 3; attr->dims[2] = mode == 6 ? 320 : 640; attr->dims[3] = 640; }
    else if (command == RKNN_QUERY_OUTPUT_ATTR) { auto* attr = static_cast<rknn_tensor_attr*>(info); attr->n_dims = 3; attr->dims[0] = 1; attr->dims[1] = mode == 2 ? 10 : 11; attr->dims[2] = 2; attr->n_elems = attr->dims[1] * 2; }
    else if (command == RKNN_QUERY_SDK_VERSION) { auto* version = static_cast<rknn_sdk_version*>(info); std::strcpy(version->api_version, "TEST-FIXTURE-NOT-NPU"); std::strcpy(version->drv_version, "NO-DEVICE"); }
    else return -5;
    return 0;
}
extern "C" int rknn_inputs_set(rknn_context, uint32_t count, rknn_input* input)
{
    return count == 1 && input->size == 640 * 640 * 3 && input->type == RKNN_TENSOR_UINT8 && input->fmt == RKNN_TENSOR_NHWC && !input->pass_through ? 0 : -8;
}
extern "C" int rknn_run(rknn_context context, rknn_run_extend*)
{
    std::lock_guard<std::mutex> lock(mutex); return contexts[context] == 3 ? -1 : 0;
}
extern "C" int rknn_outputs_get(rknn_context context, uint32_t count, rknn_output* output, rknn_output_extend*)
{
    if (count != 1 || !output->want_float) return -9;
    std::lock_guard<std::mutex> lock(mutex);
    auto* values = new float[22]{};
    values[0] = 320; values[2] = 320; values[4] = 100; values[6] = 100; values[12] = .9f;
    if (contexts[context] == 4) values[12] = __builtin_nanf("");
    output->buf = values; output->size = contexts[context] == 7 ? 4 : 22 * sizeof(float); return 0;
}
extern "C" int rknn_outputs_release(rknn_context, uint32_t count, rknn_output* output)
{
    if (count != 1 || !output->buf) return -9;
    std::lock_guard<std::mutex> lock(mutex); delete[] static_cast<float*>(output->buf); output->buf = nullptr; releases++; return 0;
}
