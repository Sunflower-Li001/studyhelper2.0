# StudyHelper 2.0 · 鸿芯智学

基于鸿蒙学习终端、LoRa 环境节点和手机 VR 的学习陪伴系统。目标是把单人学习任务、桌面环境反馈与森林成长连接起来，让学习成果可见、环境调节有据可依。

此仓库汇集 StudyHelper 与云联智控的源码、资源和硬件设计，作为 2.0 开发基线。两套项目各自已有功能；鸿蒙森林端与 LoRa、VR 之间的业务联动尚未实现。

## 目录与现有能力

| 目录 | 内容 | 当前能力 |
| --- | --- | --- |
| [openharmony-app](openharmony-app/) | ArkTS/ArkUI 应用、Python 语音、Node.js 森林快照服务 | 单人学习观察、双端任务协同、森林成长、本地保存、云同步 |
| [iot-firmware](iot-firmware/) | 三套 STM32 Keil 工程及必要 HAL/CMSIS 源码 | LoRa 采集、MQTT 网关、灯/风扇/水泵控制、状态回传和本地保护 |
| [web-vr](web-vr/) | React/Three.js 网页、手机双目 VR、离线语音资源 | 三维温室、环境与设备面板、VR 视角同步、语音控制 |
| [hardware](hardware/) | 三块板的原理图与嘉立创工程 | 网关板、采集板、执行板硬件资料 |
| [deploy](deploy/) | Nginx HTTPS 与 MQTT WebSocket 代理配置 | 网页与消息服务部署参考 |

鸿蒙应用当前使用 DeepSeek 视觉接口观察可见行为，帧差用于辅助采样，原 YOLO 服务保留作对照。双端通信使用局域网 TCP；LoRa 节点采用 STM32 HAL 固件。当前实现没有端侧 NPU 推理或 OpenHarmony 分布式软总线接入。

## 鸿蒙应用

用 DevEco Studio 打开 **`openharmony-app` 子目录**。目标 SDK、签名及操作流程见 [应用说明](openharmony-app/README.md)。首次使用时，在该目录执行：

```powershell
Copy-Item build-profile.json5.example build-profile.json5
Copy-Item entry/src/main/ets/service/LocalAiConfig.example.ets entry/src/main/ets/service/LocalAiConfig.ets
Copy-Item entry/src/main/ets/service/LocalDeploymentConfig.example.ets entry/src/main/ets/service/LocalDeploymentConfig.ets
ohpm install
```

在本机填写 API Key、服务器地址和 DevEco Studio 生成的签名配置，再构建安装。同一应用分别选择学习端 A 和森林端 B，B 使用 TCP 9090 接收 A 的任务与状态消息。

可选服务位于 `openharmony-app`：

- 森林快照：在 `cloud-server` 中执行 `npm ci`、`npm start`，默认端口 8081。
- 语音识别与合成：安装 `requirements.txt` 中的 Python 依赖，准备 Vosk 模型后执行 `python stt_server.py`，默认端口 8080。模型准备见 [模型说明](openharmony-app/model/README.md)。
- YOLO 对照实验：`detect_server.py` 与 `detect_server_onnx.py` 使用 8090 端口，二选一。当前学习状态判断不依赖此服务；`best.onnx` 为原项目模型，PyTorch 权重未打包。

## VR 网页

安装 Node.js 22.12 或以上版本，在 `web-vr` 中执行：

```powershell
npm ci
npm run dev
```

打开 `http://127.0.0.1:4173/`。正式构建执行 `npm run build`，预览执行 `npm run preview`。本仓库不提交 `dist`，使用 `start-vr.cmd` 前也需要先构建。

默认演示模式使用模拟环境数据；实物模式需要填写实际 MQTT WebSocket 地址和账号，并连接同一套网关。手机麦克风、姿态和 VR 体验需使用手机可访问的 HTTPS 页面。当前三维场景仍为云联智控温室，尚未绑定鸿蒙森林成长。

## LoRa 固件

使用 Keil MDK 5、ARM Compiler 5 与 `Keil.STM32F1xx_DFP.2.2.0` 设备包，分别打开：

```text
iot-firmware/01_Gateway/xAPP/MDK-ARM/xAPP.uvprojx
iot-firmware/02_Sensor/xAPP/MDK-ARM/xAPP.uvprojx
iot-firmware/03_Actuator/xAPP/MDK-ARM/xAPP.uvprojx
```

网关为 STM32F103C8，采集与执行节点为 STM32F103C6。网关 `User/esp8266_driver.h` 中的 Wi-Fi/MQTT 账号使用占位符，使用前填写本机配置及实际 broker 地址。执行板 PB6 控制补光灯、PB7 控制风扇、PB8 控制水泵。

MQTT 主题为 `gateway/sensor`、`gateway/control` 和 `gateway/state`。设备控制以网关/执行节点的状态回报为准，命令发送成功本身不代表负载已经动作。

## 2.0 联调计划

学习端 A → TCP → 森林端 B；B 通过 HTTP 服务桥接 MQTT，接入 LoRa 网关与手机 VR。继续使用原有的一对一 TCP 任务连接，新增桥接通道承载环境数据、设备指令和森林快照。

1. 扩展 Node.js 服务，接收环境/设备状态并向 B 提供查询与控制接口。
2. 在 B 展示环境数据，以学习模式与光照条件触发补光，并等待执行回报。
3. 将学习成果同步到网页，完成温室到森林场景的适配。
4. 增加休息/VR 模式切换；休息时暂停学习行为分析。
5. 实物验证断线恢复、设备超时、重复指令和水泵限时保护。

以上是待实现的开发计划。水泵现有环境策略使用空气湿度，不具备土壤含水率判断；学习奖励与真实浇水的联动需另行设计。

## 验证

使用 Node.js 24 或以上版本，在仓库根目录运行：

```powershell
node openharmony-app/tests/vision_rules.cjs
node --test web-vr/tests/state.test.mjs web-vr/tests/voice.test.mjs
```

鸿蒙逻辑回归包含 45 项检查，SDK、相机、网络、音频和存储使用模拟实现；网页包含 9 项状态与语音指令检查。实物摄像头、双板协作及新增跨项目联动仍需上板验收。固件导出时已核对 Keil 工程内全部源文件和包含目录存在。

## 资源与配置

真实 API Key、证书、签名密码、本机 SDK 配置、依赖安装目录和编译产物均不包含在仓库中。浏览器离线语音模型保留一份带来源与许可证的压缩包，Python 语音服务可复用它。第三方许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

本仓库提供开发源码；比赛精简源码附件需按赛事文件数量、目录层级和体积要求另行整理。
