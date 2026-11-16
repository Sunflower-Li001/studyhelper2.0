#pragma once
#include <cstdint>
#include <string>
#include <vector>

class UartController {
public:
    ~UartController() { Close(); }
    bool Open(const std::string& path, int baud);
    void Close();
    int Write(const uint8_t* bytes, size_t length);
    bool Read(std::vector<uint8_t>& bytes);
    const std::string& Error() const { return error_; }
private:
    bool Fail(const char* operation);
    int fd_ = -1;
    std::string error_;
};
