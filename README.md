# 鸿芯智学 · 桌面学习陪伴系统

[![软件检查](https://github.com/Sunflower-Li001/studyhelper2.0/actions/workflows/verify.yml/badge.svg)](https://github.com/Sunflower-Li001/studyhelper2.0/actions/workflows/verify.yml)

鸿芯智学面向单人桌面学习。学习者在A端创建任务，摄像头采集画面，云端视觉服务返回可见行为证据；A端核对并平滑学习状态，再将任务和状态同步给B端。B端展示森林成长、保存成果，并通过环境网关查看桌面光照、温湿度和设备状态。手机网页可查看三维森林与学习环境舱。

项目包含两块SC3568HA终端、两块HH-D02星闪模块、三块STM32环境节点板及配套云服务和网页。代码、硬件资料、部署说明与验证记录分目录保存。[版本记录](CHANGELOG.md) · [软件检查](https://github.com/Sunflower-Li001/studyhelper2.0/actions/workflows/verify.yml)

## 目录与现有能力

| 目录 | 内容 | 当前能力 |
| --- | --- | --- |
| [openharmony-app](openharmony-app/) | ArkTS/ArkUI 应用、Python 语音、Node.js 森林快照服务 | 单人学习观察、双端任务协同、森林成长、环境桥接、休息模式、本地保存与云同步 |
| [iot-firmware](iot-firmware/) | 三套 STM32 Keil 工程及必要 HAL/CMSIS 源码 | LoRa 采集、MQTT 网关、灯/风扇/水泵控制、状态回传和本地保护 |
| [web-vr](web-vr/) | React/Three.js 网页、手机双目 VR、离线语音资源 | 三维学习森林与学习环境舱切换、森林/环境同步、设备面板、VR 视角同步与语音控制 |
| [hardware](hardware/) | 三块板的原理图与嘉立创工程 | 网关板、采集板、执行板硬件资料 |
| [deploy](deploy/) | Nginx HTTPS 与 MQTT WebSocket 代理配置 | 网页与消息服务部署参考 |

鸿蒙应用通过DeepSeek视觉接口分析压缩后的单帧画面，帧差用于过滤无效采样。A/B双端支持UART3接星闪模块通信，局域网TCP可作备选链路；星闪只传任务和状态，不传相机画面。三块STM32板分别负责网关、环境采集和设备执行。本地RKNN推理接口已接入代码，当前视觉识别使用云端服务。

## 鸿蒙应用

同一款ArkTS/ArkUI应用安装在两块终端上，启动后分别选择A学习观察端和B森林陪伴端。A端负责任务、相机采样和状态核对；B端接收任务状态，展示森林、保存成果，并提供环境读数、设备控制和休息入口。[两端页面和验证范围](docs/BOARD_UI.md)。

用 DevEco Studio 打开 **`openharmony-app` 子目录**。目标 SDK、签名及操作流程见 [应用说明](openharmony-app/README.md)。首次使用时，在该目录执行：

```powershell
Copy-Item build-profile.json5.example build-profile.json5
Copy-Item entry/src/main/ets/service/LocalAiConfig.example.ets entry/src/main/ets/service/LocalAiConfig.ets
Copy-Item entry/src/main/ets/service/LocalDeploymentConfig.example.ets entry/src/main/ets/service/LocalDeploymentConfig.ets
Copy-Item entry/src/main/ets/service/LocalBridgeConfig.example.ets entry/src/main/ets/service/LocalBridgeConfig.ets
ohpm install
```

在本机填写API Key、服务器地址和DevEco Studio生成的签名配置，再构建安装。同一应用分别选择A端和B端。两板使用星闪时，在各自的串口连接页选择UART3，设备路径预填`/dev/ttyS3`，波特率为115200、8N1；也可选择局域网TCP链路。配对步骤见[串口与星闪通信说明](docs/SERIAL_LINK.md)。

语音、森林快照和环境桥接可以部署到云端，使日常使用脱离电脑。应用语音地址支持完整 HTTPS URL，识别、播报及环境接口带鉴权；独立目录、systemd、Nginx 路由与回退步骤见 [云端部署说明](docs/CLOUD_DEPLOYMENT.md)。

可选服务位于 `openharmony-app`：

- 森林快照：在 `cloud-server` 中执行 `npm ci`、`npm start`，默认端口 8081。
- 语音识别与合成：安装 `requirements.txt` 中的 Python 依赖，准备 Vosk 模型后执行 `python stt_server.py`，默认端口 8080。模型准备见 [模型说明](openharmony-app/model/README.md)。
- YOLO 对照实验：`detect_server.py` 为 `detect_server_onnx.py` 的兼容入口，共用 ONNX CPU 实现，端口 8090，二选一。当前学习状态判断不依赖此服务；空检测、低分或多个结果为 unknown。`best.onnx` 为原项目模型，PyTorch 权重未打包。

统一启动：先按模型说明准备 Vosk，在根目录执行 `node scripts/start-services.cjs --check`，再执行 `node scripts/start-services.cjs`；仅需 CPU 模型对照时加 `--with-yolo`。Ctrl+C 停止全部子服务。开发板接入前按 [应用说明](openharmony-app/README.md) 配置可达的局域网监听地址。

[本地 YOLO 工程配置与验收](docs/LOCAL_YOLO.md)

## VR 网页

安装 Node.js 22.12 或以上版本，在 `web-vr` 中执行：

```powershell
npm ci
npm run dev
```

打开 `http://127.0.0.1:4173/`。正式构建执行 `npm run build`，预览执行 `npm run preview`。本仓库不提交 `dist`，使用 `start-vr.cmd` 前也需要先构建。

默认演示模式使用模拟环境数据；实物模式需要填写实际 MQTT WebSocket 地址和账号，并连接同一套网关。手机麦克风、姿态和 VR 体验需使用手机可访问的 HTTPS 页面。默认进入学习森林，也可进入学习环境舱。森林视图通过带鉴权的 HTTP 接口读取 B 端成果与环境，过期状态明确标注；学习任务未暂停时不能从森林进入 VR。

## LoRa 固件

使用 Keil MDK 5、ARM Compiler 5 与 `Keil.STM32F1xx_DFP.2.2.0` 设备包，分别打开：

```text
iot-firmware/01_Gateway/xAPP/MDK-ARM/xAPP.uvprojx
iot-firmware/02_Sensor/xAPP/MDK-ARM/xAPP.uvprojx
iot-firmware/03_Actuator/xAPP/MDK-ARM/xAPP.uvprojx
```

网关为 STM32F103C8，采集与执行节点为 STM32F103C6。将网关 `User/local_network_config.example.h` 复制为同目录的 `local_network_config.h`，在本机填写 Wi-Fi、MQTT 地址与账号；真实配置已排除 Git，编译脚本会在缺失时从模板创建它。执行板 PB6 控制补光灯、PB7 控制风扇、PB8 控制水泵。

上板前按 [五板安装与验收顺序](docs/FIVE_BOARD_BRINGUP.md) 核对芯片、引脚、网络与安装文件。LoRa 参数需要单独核对，当前固件只切换透明传输模式并检查 AUX 就绪；网关和执行节点的空气湿度自动水泵演示默认关闭。

MQTT 主题为 `gateway/sensor`、`gateway/control` 和 `gateway/state`。设备控制以网关/执行节点的状态回报为准，命令发送成功本身不代表负载已经动作。

## 协同链路与验证范围

任务与学习状态由A端经UART3和星闪模块送到B端；B端通过HTTPS桥接服务读取和保存森林状态。环境链路由B端、桥接服务、MQTT网关与LoRa采集/执行节点组成，手机网页从同一服务读取森林和环境数据。

- 两块SC3568HA与两块HH-D02已完成UART3双向传输和应用配对握手；验证记录见[串口与星闪通信说明](docs/SERIAL_LINK.md)。
- A端已验证联网后的相机采样和书写识别；短暂停笔进入观察缓冲，恢复有效证据后继续计分。验证范围见[双端页面说明](docs/BOARD_UI.md)。
- B端显示环境数据和设备状态，支持补光/通风控制；系统可根据照度自动控制补光灯，学习者也能手动调整。设备控制以节点状态回报为准。
- 网页展示三维森林与环境舱，支持手机双目视图。

LoRa节点与实际负载的完整实物联动、本地NPU推理以及手机头显体验仍需分别验收。水泵采用限时手动控制。

[运行本机软件演示](docs/SOFTWARE_DEMO.md) · [桥接协议和部署](docs/BRIDGE.md) · [实际迭代记录](CHANGELOG.md)

## 验证

使用 Node.js 24 或以上版本，在仓库根目录运行：

```powershell
node openharmony-app/tests/vision_rules.cjs
node --test web-vr/tests/*.test.mjs
node --test openharmony-app/cloud-server/tests/*.test.cjs
```

软件回归由`scripts/verify-software.cjs`执行，覆盖鸿蒙逻辑、桥接/快照、网页逻辑以及模型和语音服务；Linux CI另执行Node-API异步测试与C++内存检查。各项结果以当次运行记录和[软件检查](https://github.com/Sunflower-Li001/studyhelper2.0/actions/workflows/verify.yml)为准。

鸿蒙HAP已完成Native编译、打包与本机签名；目标开发板的原生库架构和安装说明见[串口与星闪通信说明](docs/SERIAL_LINK.md)。三套STM32固件可用`./scripts/build-firmware.ps1`复现编译，生成文件不提交Git。实物验证范围按上述链路分别记录。

一键软件回归：`node scripts/verify-software.cjs`。执行前安装网页/桥接 npm 依赖及 `ai/requirements.txt`；检查不调用付费 AI，不向实物发送控制命令。

[模型准备工具](ai/README.md) · [软件验证与演示截图](docs/VALIDATION_20261112.md) · [报名字段参考](docs/参赛填写_开发团队和社区活跃度.md)

## 资源与配置

真实API Key、证书、签名密码、本机SDK配置、依赖安装目录和编译产物均不包含在仓库中。团队可授权的原创源码采用[MIT许可证](LICENSE)；驱动、模型、贴图及其他来源文件按[第三方资源说明](THIRD_PARTY_NOTICES.md)处理。原YOLO模型和部分既有图片的再分发权尚未核清，公开发布或打包提交前应从公开源码范围移出这些文件，或补齐授权与来源。

比赛源码附件从同一提交版本导出，保留开源源码及其许可证，不打入依赖安装目录、工具和构建产物。
