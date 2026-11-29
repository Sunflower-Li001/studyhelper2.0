# 鸿芯智学 · OpenHarmony双端应用

同一款ArkTS/ArkUI应用运行在两块SC3568HA终端。A端采集并压缩单帧画面，请求DeepSeek视觉服务返回行为证据，再核对学习状态；B端接收任务和状态，展示森林成长并保存成果。两端支持UART3接HH-D02星闪模块，局域网TCP是备选链路。证据不足时显示待确认并暂停成长。Python服务提供语音能力，Node.js服务提供森林快照。YOLO服务仅用于对照实验。

2026-11-10 的视觉链路、验证记录和板端复测步骤见 [单人学习视觉链路调整](docs/单人学习视觉链路调整_20261110.md)。

会话控制、断线恢复、森林本地保存及语音播放修复见[稳定性修复记录](docs/稳定性修复记录_20261110.md)。这份记录对应当时的软件版本；后续板端验证见[双端界面说明](../docs/BOARD_UI.md)和[星闪通信说明](../docs/SERIAL_LINK.md)。

可选本地 RKNN 工程已接入，默认保持云端视觉；模型、运行库和实际 NPU 需上板验收。配置及 Native 契约见 [本地 YOLO 接入说明](../docs/LOCAL_YOLO.md)。

A/B两端共用应用界面与业务代码，分别承担学习观察和森林陪伴。操作与验证范围见[双端界面说明](../docs/BOARD_UI.md)。

2026-11-17 已实测联网后的书写识别；短暂抬头、停笔增加最多 10 秒观察缓冲，两端通过 `observing` 标志暂停缓冲期间的成长和健康计分。A/B 均需更新；具体规则和实物验证边界见上述双端界面说明。

## 目录

```text
AppScope/                         应用级配置与图标资源
entry/                            HarmonyOS ArkTS HAP 模块
  src/main/ets/                   页面、服务、星闪/TCP通信与数据模型
  src/main/resources/             ArkTS 应用资源
cloud-server/                     Node.js 云同步服务（端口 8081）
detect_server.py                  本地 YOLO 检测服务（端口 8090）
detect_server_onnx.py             轻量 ONNX 检测服务（端口 8090）
stt_server.py                     Vosk 语音识别 / Edge TTS 服务（端口 8080）
model/                            Vosk 模型说明及许可（需从 VR 资源解压）
best.onnx                         YOLO 检测模型
requirements.txt                  Python 服务依赖
```

## 环境要求

- DevEco Studio：安装能够使用 OpenHarmony SDK API 12 的版本。当前工程编译、目标及最低兼容 API 均为 12。
- OpenHarmony SDK：安装匹配的 SDK；Hvigor 与 `@ohos/hvigor-ohos-plugin` 由开发环境提供。当前两块 SC3568HA 的应用系统为 32 位 ARM，HAP 必须包含 `armeabi-v7a`，不能只打包 arm64。
- ohpm：使用 DevEco Studio 配套的 ohpm。根目录 `oh-package.json5` 与 `oh-package-lock.json5` 已锁定 `@ohos/hypium` 和 `@ohos/hamock`。
- Node.js：22.12 或更高版本；自动检查使用 Node 24。
- Python：3.12 或更高版本。Python 服务依赖见 `requirements.txt`。

## 首次 clone 后初始化

在本 `openharmony-app` 目录执行以下操作。Windows PowerShell：

```powershell
Copy-Item entry/src/main/ets/service/LocalAiConfig.example.ets entry/src/main/ets/service/LocalAiConfig.ets
Copy-Item entry/src/main/ets/service/LocalDeploymentConfig.example.ets entry/src/main/ets/service/LocalDeploymentConfig.ets
Copy-Item entry/src/main/ets/service/LocalBridgeConfig.example.ets entry/src/main/ets/service/LocalBridgeConfig.ets
Copy-Item build-profile.json5.example build-profile.json5
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
ohpm install
```

macOS / Linux 的复制命令为：

```bash
cp entry/src/main/ets/service/LocalAiConfig.example.ets entry/src/main/ets/service/LocalAiConfig.ets
cp entry/src/main/ets/service/LocalDeploymentConfig.example.ets entry/src/main/ets/service/LocalDeploymentConfig.ets
cp entry/src/main/ets/service/LocalBridgeConfig.example.ets entry/src/main/ets/service/LocalBridgeConfig.ets
cp build-profile.json5.example build-profile.json5
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
ohpm install
```

### 本地配置

1. 编辑 `entry/src/main/ets/service/LocalAiConfig.ets`，将 `YOUR_API_KEY_HERE` 替换为自己的 DeepSeek API key。该文件不提交。视觉请求使用支持图片输入的 `deepseek-flash`，每次上传一张当前 JPEG；开发板需能通过 HTTPS 访问 DeepSeek。文字问答仍使用原配置。
2. 编辑 `entry/src/main/ets/service/LocalDeploymentConfig.ets`：
   - 本地直连 Python 服务时，使用可被开发板访问的主机 IP：`CLOUD_HOST` 为 `http://<host>:8081`，`DETECT_SERVER_URL` 为 `http://<host>:8090`，`DEFAULT_STT_ADDRESS` 为 `<host>`，`DEFAULT_STT_PORT` 为 `8080`。
   - 通过 nginx 网关部署时，云同步和检测地址可使用网关端口；同时把 `DEFAULT_STT_PORT` 设为网关映射的语音端口。
   - `DEFAULT_LAN_SERVER_ADDRESS` 是运行 Server 角色开发板的局域网 IP；客户端界面也可在运行时修改它。
3. 在 `LocalBridgeConfig.ets` 配置环境桥接及云快照令牌；`CLOUD_API_TOKEN` 留空时复用 `BRIDGE_TOKEN`。
4. 编辑本目录 `build-profile.json5`。模板保留 API 版本、模块和构建模式，但 `certpath`、`profile`、`storeFile` 是本机签名材料路径，`keyAlias`、`keyPassword`、`storePassword` 是本机签名信息。请在 DevEco Studio 创建/选择自己的 debug signing config，并把生成的值写入该文件。

## HarmonyOS 构建

1. 在 DevEco Studio 打开仓库根目录。
2. 确认 SDK、签名配置和 ohpm 依赖已完成；如 IDE 提示同步依赖，允许其使用根目录锁文件安装。
3. 使用 DevEco Studio 的 Build 操作构建默认 HAP。
4. 成功产物位于 `entry/build/default/outputs/default/entry-default-signed.hap`，可用 DevEco Studio / HDC 安装到目标设备。

## 服务启动

先按 [模型说明](model/README.md) 解压 Vosk 模型，安装 `requirements.txt` 与 `cloud-server` 中的 npm 依赖。在本目录执行：

```powershell
# 检查依赖
node ../scripts/start-services.cjs --check
# 默认启动语音与云快照；Ctrl+C 统一停止
.\start_services.bat
# 需要原 YOLO CPU 对照时显式开启
.\start_services.bat --with-yolo
```

Linux/macOS 使用 `node ../scripts/start-services.cjs`。可通过 `PYTHON` 指定解释器；云服务自动读取 `cloud-server/.env`。默认只监听本机：开发板接入前设置 `VOICE_HOST`、`HOST` 为局域网地址，可选 CPU 服务同理设置 `DETECT_HOST`。端口分别由 `VOICE_PORT`、`PORT`、`DETECT_PORT` 配置。

`detect_server.py` 现在是同一 ONNX 服务的兼容入口，无需 ultralytics/PyTorch。两者二选一；空检测、低分或多个结果返回 `unknown`，不会默认专注。语音识别只接受 16kHz、单声道、16 位 WAV；TTS 返回 24kHz S16LE PCM，由学习终端播放，服务器不另开播放器。

云快照鉴权与令牌配置见 [服务说明](cloud-server/README.md)。

## 推荐启动顺序

1. 完成本地配置、Python 依赖和 ohpm 安装。
2. 启动 Node.js 云同步服务（8081）。
3. 启动语音服务（8080）。
4. 视觉判断直接使用 DeepSeek，无需启动 8090；仅运行旧模型对照时启动 YOLO 服务。
5. 在 DevEco Studio 构建并安装 HAP。
6. 确保开发板能访问配置的云服务；A/B星闪配对按[串口与星闪通信说明](../docs/SERIAL_LINK.md)操作。使用备选TCP链路时，再填写B端局域网地址。

## 常见问题

- `err_missing_ai_api_key`：检查 `LocalAiConfig.ets` 是否已从模板复制并填写 key。
- ArkTS 提示找不到 `LocalAiConfig` 或 `LocalDeploymentConfig`：说明未完成首次 clone 的复制步骤。
- 签名或 SDK 错误：不要提交自己的签名文件；检查 `build-profile.json5` 是否使用了本机 DevEco Studio 生成的签名材料。
- 语音/检测服务无法访问：开发板不能访问 PC 的 `localhost`；请填写 PC 或服务器的可达 IP，并检查 8080、8081、8090（或 nginx 网关端口）和防火墙。
- 检测端口占用：不要同时启动两个检测脚本。
- ASR 未加载：按 [模型说明](model/README.md) 从 `../web-vr/public/voice/` 解压同一份 Vosk 模型，确认 `model/am/final.mdl` 存在。

## 不提交的本地内容

`.gitignore` 会排除 `LocalAiConfig.ets`、`LocalDeploymentConfig.ets`、`build-profile.json5`、`local.properties`、签名证书/keystore、缓存、构建产物、Python 虚拟环境、依赖目录和运行数据。只提交对应的 `*.example.ets` 和 `build-profile.json5.example` 模板，绝不提交真实 key、证书、密码、服务器地址或本机 SDK 路径。
