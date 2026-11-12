#include "rknn_backend.h"
#include "napi/native_api.h"
#include <atomic>
#include <cmath>
#include <memory>
#include <mutex>
#include <string>
#include <stdexcept>
#include <vector>

namespace {
struct Manager {
    std::mutex mutex;
    std::shared_ptr<study::RknnSession> session;
    std::atomic<uint32_t> epoch{0}, pending{0};
    uint32_t loadedEpoch = 0;
} manager;
enum class Operation { Initialize, Infer, Release };
struct Work {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    Operation operation;
    uint32_t epoch = 0, classes = 0, width = 0, height = 0, stride = 0, rotation = 0;
    std::vector<uint8_t> bytes;
    std::string result, error;
    ~Work() { manager.pending.fetch_sub(1); }
};

bool Require(napi_env env, napi_status status, const char* message)
{
    if (status == napi_ok) return true;
    bool pending = false;
    if (napi_is_exception_pending(env, &pending) != napi_ok || !pending) napi_throw_error(env, nullptr, message);
    return false;
}
bool ReadNumber(napi_env env, napi_value value, uint32_t maximum, uint32_t& output)
{
    napi_valuetype type = napi_undefined;
    if (!Require(env, napi_typeof(env, value, &type), "Cannot inspect numeric argument")) return false;
    if (type != napi_number) { napi_throw_type_error(env, nullptr, "Expected a number"); return false; }
    double number = 0;
    if (!Require(env, napi_get_value_double(env, value, &number), "Cannot read numeric argument")) return false;
    if (!std::isfinite(number) || number < 0 || number > maximum || std::floor(number) != number) {
        napi_throw_range_error(env, nullptr, "Numeric argument is outside its integer range"); return false;
    }
    output = static_cast<uint32_t>(number); return true;
}
bool ReadBuffer(napi_env env, napi_value value, size_t maximum, const uint8_t*& output, size_t& length)
{
    bool arrayBuffer = false;
    if (!Require(env, napi_is_arraybuffer(env, value, &arrayBuffer), "Cannot inspect pixel/model buffer")) return false;
    if (!arrayBuffer) { napi_throw_type_error(env, nullptr, "Expected an owned ArrayBuffer"); return false; }
    void* pointer = nullptr;
    if (!Require(env, napi_get_arraybuffer_info(env, value, &pointer, &length), "Cannot read buffer")) return false;
    if (!pointer || !length || length > maximum) { napi_throw_range_error(env, nullptr, "Buffer size is outside the supported bound"); return false; }
    output = static_cast<uint8_t*>(pointer); return true;
}
void Execute(napi_env, void* pointer)
{
    auto& data = *static_cast<Work*>(pointer);
    try {
        if (data.epoch != manager.epoch.load()) throw std::runtime_error("Local inference was cancelled");
        if (data.operation == Operation::Initialize) {
            auto next = std::make_shared<study::RknnSession>(std::move(data.bytes), data.classes);
            std::shared_ptr<study::RknnSession> previous;
            {
                std::lock_guard<std::mutex> lock(manager.mutex);
                if (data.epoch != manager.epoch.load()) throw std::runtime_error("Model initialization was cancelled");
                previous = std::move(manager.session); manager.session = next; manager.loadedEpoch = data.epoch;
            }
            data.result = next->Description();
        } else if (data.operation == Operation::Release) {
            std::shared_ptr<study::RknnSession> previous;
            {
                std::lock_guard<std::mutex> lock(manager.mutex);
                if (data.epoch == manager.epoch.load()) previous = std::move(manager.session);
            }
            data.result = "{\"released\":true}";
        } else {
            std::shared_ptr<study::RknnSession> session;
            {
                std::lock_guard<std::mutex> lock(manager.mutex);
                if (manager.loadedEpoch == data.epoch) session = manager.session;
            }
            if (!session) throw std::runtime_error("Local model is not initialized");
            data.result = session->Infer(data.bytes.data(), data.bytes.size(), data.width, data.height, data.stride, data.rotation);
            if (data.epoch != manager.epoch.load()) throw std::runtime_error("Local inference was cancelled");
        }
    } catch (const std::exception& error) { data.error = error.what(); }
    catch (...) { data.error = "Local inference failed"; }
    data.bytes.clear();
}
void Complete(napi_env env, napi_status status, void* pointer)
{
    std::unique_ptr<Work> data(static_cast<Work*>(pointer));
    if (status != napi_ok && data->error.empty()) data->error = "Native operation was cancelled";
    napi_value text = nullptr, result = nullptr;
    bool valid = Require(env, napi_create_string_utf8(env, data->error.empty() ? data->result.c_str() : data->error.c_str(), NAPI_AUTO_LENGTH, &text), "Cannot create native result");
    if (valid && !data->error.empty()) valid = Require(env, napi_create_error(env, nullptr, text, &result), "Cannot create native error");
    if (valid) Require(env, data->error.empty() ? napi_resolve_deferred(env, data->deferred, text) : napi_reject_deferred(env, data->deferred, result), "Cannot settle native operation");
    else {
        napi_value exception = nullptr;
        if (napi_get_and_clear_last_exception(env, &exception) == napi_ok) Require(env, napi_reject_deferred(env, data->deferred, exception), "Cannot reject native operation");
    }
    Require(env, napi_delete_async_work(env, data->work), "Cannot release native async work");
}
napi_value Queue(napi_env env, std::unique_ptr<Work> data)
{
    napi_value promise = nullptr, name = nullptr;
    if (!Require(env, napi_create_string_utf8(env, "StudyYolo", NAPI_AUTO_LENGTH, &name), "Cannot name native work")
        || !Require(env, napi_create_promise(env, &data->deferred, &promise), "Cannot create native promise")) return nullptr;
    if (!Require(env, napi_create_async_work(env, nullptr, name, Execute, Complete, data.get(), &data->work), "Cannot create native work")) return nullptr;
    if (!Require(env, napi_queue_async_work(env, data->work), "Cannot queue native work")) {
        Require(env, napi_delete_async_work(env, data->work), "Cannot clean up unqueued native work"); return nullptr;
    }
    data.release(); return promise;
}
std::unique_ptr<Work> NewWork(napi_env env, Operation operation)
{
    const uint32_t previous = manager.pending.fetch_add(1);
    if (previous >= (operation == Operation::Release ? 4u : 2u)) {
        manager.pending.fetch_sub(1); napi_throw_error(env, nullptr, "Local inference queue is full"); return nullptr;
    }
    try { auto work = std::make_unique<Work>(); work->operation = operation; return work; }
    catch (...) { manager.pending.fetch_sub(1); napi_throw_error(env, nullptr, "Cannot allocate native work"); return nullptr; }
}
napi_value Initialize(napi_env env, napi_callback_info info)
{
    size_t argc = 3; napi_value argv[3] = {nullptr, nullptr, nullptr};
    if (!Require(env, napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr), "Cannot read model arguments")) return nullptr;
    if (argc != 2) { napi_throw_type_error(env, nullptr, "initialize expects model and class count"); return nullptr; }
    const uint8_t* model = nullptr; size_t bytes = 0; uint32_t classes = 0;
    if (!ReadBuffer(env, argv[0], 96u * 1024 * 1024, model, bytes) || !ReadNumber(env, argv[1], 252, classes)) return nullptr;
    if (!classes) { napi_throw_range_error(env, nullptr, "Class count must be positive"); return nullptr; }
    auto data = NewWork(env, Operation::Initialize); if (!data) return nullptr;
    try { data->bytes.assign(model, model + bytes); }
    catch (...) { napi_throw_error(env, nullptr, "Cannot copy model buffer"); return nullptr; }
    data->classes = classes; data->epoch = manager.epoch.fetch_add(1) + 1;
    return Queue(env, std::move(data));
}
napi_value Infer(napi_env env, napi_callback_info info)
{
    size_t argc = 6; napi_value argv[6] = {nullptr, nullptr, nullptr, nullptr, nullptr, nullptr};
    if (!Require(env, napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr), "Cannot read image arguments")) return nullptr;
    if (argc != 5) { napi_throw_type_error(env, nullptr, "infer expects RGBA, width, height, row stride and rotation"); return nullptr; }
    const uint8_t* pixels = nullptr; size_t bytes = 0;
    auto data = NewWork(env, Operation::Infer); if (!data) return nullptr;
    if (!ReadBuffer(env, argv[0], 64u * 1024 * 1024, pixels, bytes)
        || !ReadNumber(env, argv[1], 4096, data->width) || !ReadNumber(env, argv[2], 4096, data->height)
        || !ReadNumber(env, argv[3], 20480, data->stride) || !ReadNumber(env, argv[4], 270, data->rotation)) return nullptr;
    if (!data->width || !data->height || data->stride < data->width * 4 || data->stride > data->width * 4 + 4096
        || bytes < size_t(data->stride) * data->height || data->rotation % 90) { napi_throw_range_error(env, nullptr, "Invalid image geometry"); return nullptr; }
    try { data->bytes.assign(pixels, pixels + bytes); }
    catch (...) { napi_throw_error(env, nullptr, "Cannot copy image buffer"); return nullptr; }
    data->epoch = manager.epoch.load(); return Queue(env, std::move(data));
}
napi_value Release(napi_env env, napi_callback_info info)
{
    size_t argc = 1; napi_value argv[1] = {nullptr};
    if (!Require(env, napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr), "Cannot read release arguments")) return nullptr;
    if (argc) { napi_throw_type_error(env, nullptr, "release expects no arguments"); return nullptr; }
    auto data = NewWork(env, Operation::Release); if (!data) return nullptr;
    data->epoch = manager.epoch.fetch_add(1) + 1; return Queue(env, std::move(data));
}
napi_value Status(napi_env env, napi_callback_info)
{
    bool initialized;
    { std::lock_guard<std::mutex> lock(manager.mutex); initialized = manager.session && manager.loadedEpoch == manager.epoch.load(); }
    napi_value value = nullptr;
    if (!Require(env, napi_create_string_utf8(env, initialized ? "{\"backend\":\"rknn\",\"initialized\":true}" : "{\"backend\":\"rknn\",\"initialized\":false}", NAPI_AUTO_LENGTH, &value), "Cannot create native status")) return nullptr;
    return value;
}
napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor properties[] = {
        {"initialize", nullptr, Initialize, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"infer", nullptr, Infer, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"release", nullptr, Release, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"status", nullptr, Status, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    if (!Require(env, napi_define_properties(env, exports, sizeof(properties) / sizeof(properties[0]), properties), "Cannot register native inference")) return nullptr;
    const auto cleanup = [](void*) {
        manager.epoch.fetch_add(1);
        std::shared_ptr<study::RknnSession> previous;
        { std::lock_guard<std::mutex> lock(manager.mutex); previous = std::move(manager.session); }
    };
    if (!Require(env, napi_add_env_cleanup_hook(env, cleanup, nullptr), "Cannot register native cleanup")) return nullptr;
    return exports;
}
}
NAPI_MODULE(study_yolo, Init)
