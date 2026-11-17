# UART 串口测试工程

从用户提供的 `UartNapiDemo1.zip` 整理，保留独立包名 `com.xdw.uartnapidemo1`。可与 `com.example.studyhelper` 分别安装。原始压缩包与修改前项目已保存在本机 `test-results/sparklink-backup-20261116`，该目录不提交 Git。

## 直接使用

1. 在 DevEco Studio 打开本目录。公共 `build-profile.json5.example` 为无密钥模板；本机已有不提交的 `build-profile.json5` 和匹配 Demo 包名的测试 Profile。其他电脑需要在 DevEco 中配置自己的签名。
2. 编译安装到 SC3568HA，打开 **UART 串口测试**。用户已确认使用 UART3，路径默认 `/dev/ttyS3`，波特率默认 115200；两项均可手动修改。
3. 打开串口，发送文本、带 CRLF 的文本或十六进制字节。接收区自动显示 UTF-8 文本与 HEX；HEX 为收到的原始字节。
4. 离开页面会关闭串口。测试主应用前先关闭独立 Demo 的串口，避免两个应用同时读取同一设备。

如果错误包含 `Permission denied`，需要按开发板系统策略配置指定 UART 的访问权限；如果包含 `No such file`，先核对设备节点和引脚复用。打开串口成功表示本机设备可访问，星闪无线连通需由模块状态及对端收发确认。

接线为本板 TX 接模块 RX、本板 RX 接模块 TX、GND 共地；供电、IO 电平、引脚号及所用 UART 均以实物资料为准。此项目不包含 HH-D02 的 SLE 配对/透传固件。

## 与主应用的关系

主应用已有 A 客户端和 B 服务端各自独立的串口连接页面，并复用本工程的 Native 源码构建 `libstudy_uart.so`。主应用的使用步骤见 [串口通信说明](../docs/SERIAL_LINK.md)。独立 Demo 仅用于原始字节联调。

## 验证

Native 核心在 Linux/WSL 使用伪终端验证非阻塞读取、全字节双向传输、部分写入/背压、错误路径和关闭，并启用 AddressSanitizer、UndefinedBehaviorSanitizer：

```bash
g++ -std=c++17 -Wall -Wextra -Werror -fsanitize=address,undefined -fno-omit-frame-pointer uart-demo/entry/src/main/cpp/uart_core.cpp uart-demo/tests/uart_core_test.cpp -o /tmp/studyhelper-uart-check
/tmp/studyhelper-uart-check
```

ArkTS/Native 声明：`openUart(path, baud): boolean`、`closeUart(): void`、`writeData(bytes): number`、`readData(): Uint8Array`。写入返回实际接受字节数，读取立即返回；UI 处理部分写入并清理轮询定时器。Native 控制器由当前 JS 环境持有并在环境销毁时清理，不保存 ArkTS 对象或异步借用 TypedArray 内存。

当前 SC3568HA 为 32 位 ARM 应用系统，工程使用 OpenHarmony SDK12 并包含 `armeabi-v7a`。仅打包 arm64 会导致串口 Native 模块无法加载。

2026-11-17 已在两块板上确认 UART3 可打开，现有 HH-D02 固件可双向转发，但反向会替换非打印字节并在连续大块发送时丢片。Demo 因此采用 16 字节、40ms 间隔发送；它仍是原始字节测试工具，会如实显示模块对中文与换行的修改。主应用另以 JSON Unicode 转义和对象边界分帧兼容该固件；本次未重烧星闪固件。
