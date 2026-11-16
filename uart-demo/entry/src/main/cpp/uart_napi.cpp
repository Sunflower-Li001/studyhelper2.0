#include "uart_core.h"
#include <napi/native_api.h>
#include <cmath>
#include <algorithm>
#include <new>
#ifndef UART_MODULE_NAME
#define UART_MODULE_NAME "entry"
#endif

namespace {
bool Args(napi_env env, napi_callback_info info, size_t& count, napi_value* values, UartController*& port)
{
    void* data = nullptr;
    if (napi_get_cb_info(env, info, &count, values, nullptr, &data) != napi_ok || !data) {
        napi_throw_error(env, nullptr, "Cannot read UART call arguments"); return false;
    }
    port = static_cast<UartController*>(data);
    return true;
}

napi_value Open(napi_env env, napi_callback_info info)
{
    size_t count = 2; napi_value values[2]{}; UartController* port = nullptr;
    if (!Args(env, info, count, values, port)) { return nullptr; }
    napi_valuetype first, second;
    if (count != 2 || napi_typeof(env, values[0], &first) != napi_ok || first != napi_string
        || napi_typeof(env, values[1], &second) != napi_ok || second != napi_number) {
        napi_throw_type_error(env, nullptr, "openUart expects a device path and baud rate"); return nullptr;
    }
    size_t length = 0; double baud = 0;
    if (napi_get_value_string_utf8(env, values[0], nullptr, 0, &length) != napi_ok || length == 0 || length > 255
        || napi_get_value_double(env, values[1], &baud) != napi_ok || !std::isfinite(baud)
        || baud != std::floor(baud) || baud < 1 || baud > 921600) {
        napi_throw_range_error(env, nullptr, "Invalid serial path or baud rate"); return nullptr;
    }
    char path[256]{};
    if (napi_get_value_string_utf8(env, values[0], path, sizeof(path), &length) != napi_ok) { return nullptr; }
    if (!port->Open(std::string(path, length), static_cast<int>(baud))) {
        napi_throw_error(env, nullptr, port->Error().c_str()); return nullptr;
    }
    napi_value result = nullptr;
    if (napi_get_boolean(env, true, &result) != napi_ok) { return nullptr; }
    return result;
}

napi_value Close(napi_env env, napi_callback_info info)
{
    size_t count = 0; UartController* port = nullptr;
    if (!Args(env, info, count, nullptr, port)) { return nullptr; }
    port->Close(); napi_value result = nullptr;
    if (napi_get_undefined(env, &result) != napi_ok) { return nullptr; }
    return result;
}

napi_value Write(napi_env env, napi_callback_info info)
{
    size_t count = 1; napi_value values[1]{}; UartController* port = nullptr;
    if (!Args(env, info, count, values, port)) { return nullptr; }
    bool typed = false;
    if (count != 1 || napi_is_typedarray(env, values[0], &typed) != napi_ok || !typed) {
        napi_throw_type_error(env, nullptr, "writeData expects Uint8Array"); return nullptr;
    }
    napi_typedarray_type type; size_t length = 0, offset = 0; void* bytes = nullptr; napi_value buffer;
    if (napi_get_typedarray_info(env, values[0], &type, &length, &bytes, &buffer, &offset) != napi_ok
        || type != napi_uint8_array || !bytes || length == 0 || length > 4096) {
        napi_throw_range_error(env, nullptr, "Expected a Uint8Array of 1..4096 bytes"); return nullptr;
    }
    int written = port->Write(static_cast<uint8_t*>(bytes), length);
    if (written < 0) { napi_throw_error(env, nullptr, port->Error().c_str()); return nullptr; }
    napi_value result = nullptr;
    if (napi_create_int32(env, written, &result) != napi_ok) { return nullptr; }
    return result;
}

napi_value Read(napi_env env, napi_callback_info info)
{
    size_t count = 0; UartController* port = nullptr;
    if (!Args(env, info, count, nullptr, port)) { return nullptr; }
    std::vector<uint8_t> bytes;
    if (!port->Read(bytes)) { napi_throw_error(env, nullptr, port->Error().c_str()); return nullptr; }
    napi_value buffer = nullptr, result = nullptr; void* data = nullptr;
    if (napi_create_arraybuffer(env, bytes.size(), &data, &buffer) != napi_ok) { return nullptr; }
    if (!bytes.empty()) { std::copy(bytes.begin(), bytes.end(), static_cast<uint8_t*>(data)); }
    if (napi_create_typedarray(env, napi_uint8_array, bytes.size(), buffer, 0, &result) != napi_ok) { return nullptr; }
    return result;
}

void Cleanup(void* data) { delete static_cast<UartController*>(data); }
napi_value Init(napi_env env, napi_value exports)
{
    auto* port = new (std::nothrow) UartController();
    if (!port) { napi_throw_error(env, nullptr, "UART allocation failed"); return nullptr; }
    if (napi_add_env_cleanup_hook(env, Cleanup, port) != napi_ok) { delete port; return nullptr; }
    napi_property_descriptor properties[] = {
        {"openUart", nullptr, Open, nullptr, nullptr, nullptr, napi_default, port},
        {"closeUart", nullptr, Close, nullptr, nullptr, nullptr, napi_default, port},
        {"writeData", nullptr, Write, nullptr, nullptr, nullptr, napi_default, port},
        {"readData", nullptr, Read, nullptr, nullptr, nullptr, napi_default, port}
    };
    if (napi_define_properties(env, exports, 4, properties) != napi_ok) { return nullptr; }
    return exports;
}
napi_module module = {1, 0, nullptr, Init, UART_MODULE_NAME, nullptr, {0}};
}
extern "C" __attribute__((constructor)) void RegisterUartModule() { napi_module_register(&module); }
