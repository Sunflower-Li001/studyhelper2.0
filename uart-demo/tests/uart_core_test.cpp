#include "../entry/src/main/cpp/uart_core.h"
#include <cassert>
#include <chrono>
#include <cstdlib>
#include <fcntl.h>
#include <iostream>
#include <poll.h>
#include <thread>
#include <unistd.h>

int main()
{
    int master = posix_openpt(O_RDWR | O_NOCTTY | O_NONBLOCK);
    assert(master >= 0 && grantpt(master) == 0 && unlockpt(master) == 0);
    const std::string device = ptsname(master);
    UartController port;
    assert(!port.Open("/etc/passwd", 115200));
    assert(!port.Open(device, 12345));
    assert(port.Open(device, 115200));
    std::vector<uint8_t> data;
    auto start = std::chrono::steady_clock::now();
    assert(port.Read(data) && data.empty());
    assert(std::chrono::steady_clock::now() - start < std::chrono::milliseconds(100));
    std::vector<uint8_t> payload(256);
    for (size_t i = 0; i < payload.size(); ++i) { payload[i] = static_cast<uint8_t>(i); }
    assert(write(master, payload.data(), payload.size()) == 256);
    std::vector<uint8_t> received;
    for (int i = 0; i < 100 && received.size() < payload.size(); ++i) {
        assert(port.Read(data)); received.insert(received.end(), data.begin(), data.end());
        std::this_thread::sleep_for(std::chrono::milliseconds(1));
    }
    assert(received == payload);
    assert(port.Write(payload.data(), payload.size()) == 256);
    pollfd ready{master, POLLIN, 0}; assert(poll(&ready, 1, 1000) == 1);
    uint8_t output[4096]; auto count = read(master, output, sizeof(output));
    assert(count == 256 && std::vector<uint8_t>(output, output + count) == payload);
    std::vector<uint8_t> large(4096, 0x55); bool backpressure = false;
    for (int i = 0; i < 100; ++i) {
        int written = port.Write(large.data(), large.size());
        assert(written >= 0 && written <= 4096);
        if (written < 4096) { backpressure = true; break; }
    }
    assert(backpressure);
    port.Close(); port.Close();
    assert(!port.Read(data)); assert(port.Write(payload.data(), payload.size()) < 0);
    assert(!port.Open("/dev/no-such-uart-demo-device", 115200));
    close(master);
    std::cout << "UART PTY checks passed: nonblocking, binary round trip, short writes, validation, cleanup\n";
}
