#include "uart_core.h"
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <termios.h>
#include <unistd.h>

bool UartController::Fail(const char* operation)
{
    error_ = std::string(operation) + ": " + std::strerror(errno);
    return false;
}

bool UartController::Open(const std::string& path, int baud)
{
    speed_t speed;
    switch (baud) {
        case 9600: speed = B9600; break;
        case 19200: speed = B19200; break;
        case 38400: speed = B38400; break;
        case 57600: speed = B57600; break;
        case 115200: speed = B115200; break;
        case 230400: speed = B230400; break;
        case 460800: speed = B460800; break;
        case 921600: speed = B921600; break;
        default: error_ = "Unsupported baud rate"; return false;
    }
    if (path.rfind("/dev/", 0) != 0 || path.size() > 255 || path.find('\0') != std::string::npos) {
        error_ = "Expected an absolute /dev/ serial device path";
        return false;
    }
    Close();
    fd_ = open(path.c_str(), O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC);
    if (fd_ < 0) { return Fail("open"); }
    termios options{};
    if (tcgetattr(fd_, &options) != 0) { Fail("tcgetattr"); Close(); return false; }
    options.c_iflag &= ~(IGNBRK | BRKINT | PARMRK | ISTRIP | INLCR | IGNCR | ICRNL | IXON | IXOFF | IXANY);
    options.c_oflag &= ~OPOST;
    options.c_lflag &= ~(ICANON | ECHO | ECHOE | ECHONL | ISIG | IEXTEN);
    options.c_cflag &= ~(PARENB | CSTOPB | CSIZE | CRTSCTS);
    options.c_cflag |= CS8 | CLOCAL | CREAD;
    options.c_cc[VMIN] = 0;
    options.c_cc[VTIME] = 0;
    if (cfsetispeed(&options, speed) != 0 || cfsetospeed(&options, speed) != 0
        || tcsetattr(fd_, TCSANOW, &options) != 0 || tcflush(fd_, TCIOFLUSH) != 0) {
        Fail("configure"); Close(); return false;
    }
    error_.clear();
    return true;
}

void UartController::Close()
{
    if (fd_ >= 0) { close(fd_); fd_ = -1; }
}

int UartController::Write(const uint8_t* bytes, size_t length)
{
    if (fd_ < 0) { error_ = "UART is closed"; return -1; }
    if (!bytes || length == 0 || length > 4096) { error_ = "Expected 1..4096 bytes"; return -1; }
    ssize_t count;
    do { count = write(fd_, bytes, length); } while (count < 0 && errno == EINTR);
    if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) { return 0; }
    if (count < 0) { Fail("write"); return -1; }
    return static_cast<int>(count);
}

bool UartController::Read(std::vector<uint8_t>& bytes)
{
    bytes.clear();
    if (fd_ < 0) { error_ = "UART is closed"; return false; }
    uint8_t buffer[4096];
    ssize_t count;
    do { count = read(fd_, buffer, sizeof(buffer)); } while (count < 0 && errno == EINTR);
    if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) { return true; }
    if (count < 0) { return Fail("read"); }
    bytes.assign(buffer, buffer + count);
    return true;
}
