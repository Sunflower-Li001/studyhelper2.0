# 五块板安装与验收

当前组合为两块 SC3568HA、STM32 网关、采集节点和执行节点。星闪模块留待后续接入。本轮不需要 WSL。

## 安装文件

| 设备 | 安装内容 | 条件 |
| --- | --- | --- |
| A：SC3568HA 学习观察端 | `openharmony-app/entry/build/default/outputs/default/entry-default-signed.hap`，首页选择 A | 已有兼容的 OpenHarmony 标准系统，能通过 HDC 调试，具备相机；云端视觉需要互联网 |
| B：SC3568HA 森林陪伴端 | 与 A 相同的 HAP，首页选择 B | 与 A 在可互访的局域网；先检查系统版本、安装权限和签名兼容性 |
| 网关 | `iot-firmware/01_Gateway/xAPP/MDK-ARM/xAPP/xAPP.hex` | 工程目标 STM32F103C8，配 LoRa 和支持 MQTT AT 指令的 ESP8266 |
| 采集节点 | `iot-firmware/02_Sensor/xAPP/MDK-ARM/xAPP/xAPP.hex` | 工程目标 STM32F103C6，配 LoRa、AHT30、BH1750 |
| 执行节点 | `iot-firmware/03_Actuator/xAPP/MDK-ARM/xAPP/xAPP.hex` | 工程目标 STM32F103C6，配 LoRa 与对应的负载驱动电路 |

两块 SC 安装应用，无需为此次应用更新重刷操作系统。若当前系统不兼容，先识别系统版本，再选择对应的适配方案。三块 STM32 使用各自的 HEX；烧录前核对实物芯片丝印、Flash 容量和 PCB 引脚。通过与实物匹配的 SWD 调试器、Keil 下载配置烧录，不能将串口线当作 SWD 烧录器使用。

HEX 和 HAP 含本机配置，连同本机上板包一起留在 Git 忽略目录内，不上传 GitHub 或作为公开附件传播。

## 串口、传感器和执行接口

| 接口 | 网关 | 采集节点 | 执行节点 |
| --- | --- | --- | --- |
| LoRa UART | USART2 PA2 TX / PA3 RX，9600 | 同左 | 同左 |
| LoRa AUX / MD0 / MD1 | PA0 / PA11 / PA12 | PA4 / PA5 / PA6 | PA4 / PA5 / PA6 |
| ESP8266 | USART3 PB10 TX / PB11 RX，115200；复位 PB15 | — | — |
| 传感器 I²C | — | PB8 SCL / PB9 SDA | — |
| 负载输出 | — | — | PB6 补光、PB7 风扇、PB8 水泵 |
| 调试日志 | USART1 PA9 TX / PA10 RX，115200 | 同左 | 同左 |

上述为当前源码引脚，不代替实物原理图。外接 UART 应核对模块电平、TX/RX 交叉和共地；负载使用驱动电路和匹配的电源。执行代码按高电平有效处理，首次测试断开水泵和其他实际负载，先确认驱动极性与上电状态。

LoRa 的 AT 配置段目前注释未执行，`lora_config()` 只切换正常传输模式并读取 AUX。头文件里的默认频道值不代表模块已应用该参数。三只模块需按实际型号手册检查频段、频道、空中速率、地址/网络模式，以及 9600 的串口速率，确认可以透明传输。

ESP8266 需要支持 `AT+MQTTUSERCFG`、`AT+MQTTCONN`、`AT+MQTTPUB`、`AT+MQTTSUB`。仅支持普通 TCP 的 AT 固件不能直接执行当前网关 MQTT 流程。

## 网关与桥接的网络配置

1. 网关复制 `iot-firmware/01_Gateway/xAPP/User/local_network_config.example.h` 为同目录 `local_network_config.h`，填写自己的 Wi-Fi 和 MQTT 配置。在根目录执行 `./scripts/build-firmware.ps1` 重新编译。本机已填写真实配置，重新复制模板会覆盖它。
2. A 与 B 接入可互访的局域网，避免无线客户端隔离。B 开启 A/B 配对，查看 B 的实际 IP、端口和配对码；A 填写相同信息后连接，默认 TCP 端口 9090。
3. 完整环境联动还需要运行 Node.js 桥接服务。保留既有云端 MQTT 并不代表云端已经部署 HTTP 桥接；桥接可先运行在本机电脑上。电脑接入开发板可达的网络后，确认其当前 IP。
4. 在 `openharmony-app/cloud-server` 复制 `.env.example` 为 `.env`，设置 `BRIDGE_MODE=live`、`MQTT_URL`、`MQTT_USERNAME`、`MQTT_PASSWORD`。`HOST` 填电脑在该网络的实际 IP；`BRIDGE_TOKEN` 使用自己的至少 16 字符随机令牌，`BRIDGE_ROOM` 与应用一致。在该目录运行 `npm start`，监听端口默认 8081。
5. 在 `openharmony-app/entry/src/main/ets/service/LocalBridgeConfig.ets` 设置 `BRIDGE_ENABLED=true`、`BRIDGE_URL=http://电脑实际IP:8081`，并与服务使用相同房间和令牌。重新构建 HAP 后安装。开发板不能使用电脑的 `127.0.0.1` 地址访问服务；检查局域网可达性及防火墙对应端口。

源码模板默认关闭桥接。2026-11-14 的本机上板包已启用 HTTPS 云端语音、快照和 live 环境桥接，日常运行不需要电脑常驻；自行克隆编译时仍需填写自己的私有配置。云端配置及回退见 [部署说明](CLOUD_DEPLOYMENT.md)。A/B 配对依然填写 B 板的局域网 IP；本地 RKNN 模型与运行库需单独准备。

完整数据链为：A → TCP → B → HTTP 桥接 → 云端 MQTT → ESP8266 网关 → LoRa 采集/执行节点。节点反馈沿反向链路返回。手机网页可作为同一服务的附加入口，不计入五块板。

## 推荐验收顺序

1. **SC 系统与安装。** 每次接一块 SC，确认 `hdc list targets` 能识别，再检查系统与 HAP 安装结果；分别进入 A/B 首页和任务页面，核对显示与触控。
2. **A/B 协同。** 暂不接负载，验证连接、开始任务、暂停、继续、结束与断线重连；B 的任务与树状态应与 A 一致。摄像头无有效证据时不得默认专注或累计成长。
3. **相机与视觉。** 在 A 上验证实际预览、采样和联网请求，依次观察单人、离开、遮挡及证据不足时的结果；记录机位、光线和实际输出。本地 NPU 走独立验收步骤。
4. **网关与采集。** 三块 STM32 分别烧录；检查网关 Wi-Fi/MQTT 日志、LoRa 就绪、采集日志及返回读数，确认新数据持续更新。云端鉴权通过不能替代这些实物检查。
5. **桥接与反馈。** 启动 live 服务并更新 HAP，在 B 查看新鲜的传感器/设备反馈；断开网关后应显示离线或过期，不能继续显示有效控制结果。
6. **输出与负载。** 先确认灯、风扇、水泵的输出极性和回报，再逐项接入对应负载。水泵保持显式确认与限时运行；网关和执行节点默认关闭空气湿度自动浇水演示，最大运行时间保护保留。

2026-11-13 本机验证：三套 Keil 固件均 0 错误、0 警告，云端 MQTT CONNECT 接受本机账号；验证程序没有订阅或发布设备主题。板端安装、无线传输、传感器和实际负载的结果由本轮实测补充。
