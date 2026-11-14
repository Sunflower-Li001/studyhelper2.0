# 脱离电脑运行：云端服务接入

两块鸿蒙板负责录音、播放、任务和森林界面；云服务器运行语音、快照与 HTTP/MQTT 桥接。A/B 的 TCP 配对仍使用开发板局域网地址。云端视觉和在线播报需要互联网，云端部署不等同于全系统离线运行。

## 独立部署目录和接口

保留已有的 `sh-cloud`、`sh-voice`、`sh-detect` 和 MQTT 服务，新服务使用独立目录与端口：

| 服务 | 目录 | 监听地址 | HTTPS 接口 |
| --- | --- | --- | --- |
| 语音 | `/home/ubuntu/studyhelper2/voice` | `127.0.0.1:18080` | `/studyhelper-voice/health`、`/asr`、`/tts`，后两者同样带此前缀 |
| 快照与环境桥接 | `/home/ubuntu/studyhelper2/cloud-server` | `127.0.0.1:18081` | `/api/status`、`/api/save/…`、`/api/load/…`、`/api/list/…`、`/api/bridge/…` |

HTTPS 使用现有站点的有效证书，保留 `/mqtt`、网页和旧 HTTP 路由。在现有 HTTPS `server` 块内 include [路由片段](../deploy/studyhelper2-locations.conf)，先备份站点配置，执行 `nginx -t` 通过后再 reload。语音入口通过 Nginx `auth_request` 复用桥接令牌校验，详见 [Nginx 官方说明](https://nginx.org/en/docs/http/ngx_http_auth_request_module.html)。

## 服务准备

1. 将 `cloud-server` 的 `server.js`、`bridge.js`、`package.json` 和锁文件放到独立目录，用 Node 22.12 或以上执行 `npm ci --omit=dev --ignore-scripts`。systemd 必须使用已核实的新 Node 绝对路径，不能依赖交互终端里的 nvm 默认版本。
2. 将 `stt_server.py`、[WSGI 入口](../deploy/voice_wsgi.py)和 [语音依赖](../deploy/requirements-voice.txt)放到 `voice`。Vosk 的 `model/am/final.mdl` 必须存在，可链接到原服务的模型目录。
3. 创建独立 `.venv` 并安装语音依赖。若系统没有 ensurepip、但已有 pip >=22.3，可使用 `python3 -m venv --without-pip .venv` 和 `python3 -m pip --python .venv install -r voice/requirements.txt`，不会升级旧服务的 Python 包；参见 [pip 官方文档](https://pip.pypa.io/en/stable/topics/python-option/)。已有基础包版本匹配时，可创建带 `--system-site-packages` 的环境只读复用，只有新版 edge-tts、Gunicorn 等差异包安装到 `.venv`；此时需保留运行用户的包搜索路径。
4. `cloud.env` 由本机私有配置生成或在服务器手动填写，权限为 0600。包含 HOST、PORT、BRIDGE_MODE、BRIDGE_ROOM、BRIDGE_TOKEN、MQTT_URL、MQTT_USERNAME、MQTT_PASSWORD、DATA_DIR；不提交真实配置。初次验证 `BRIDGE_LIGHT_POLICY=false`，避免自动控制未验收的负载。
5. 使用 [云服务模板](../deploy/studyhelper2-cloud.service.example)和 [语音模板](../deploy/studyhelper2-voice.service.example)，替换 Node 路径并核对用户、目录。先 start 检查内部接口，再 enable 设置开机启动。语音使用一个 Gunicorn worker、两个线程，加载一份 Vosk 模型。

旧环境的 `edge-tts 7.2.8` 实测返回 403。新版依赖固定为 7.3.1，并以真实非空 PCM 返回作为播报验收条件，不能只看 `/health`。上游发布见 [edge-tts](https://github.com/rany2/edge-tts/releases)。

## 鸿蒙私有配置

在 `LocalDeploymentConfig.ets` 中设置 `CLOUD_HOST=https://服务器地址`，`DEFAULT_STT_ADDRESS=https://服务器地址/studyhelper-voice`。语音地址支持完整 HTTPS URL，也保留 IP 加默认端口的局域网用法。

在 `LocalBridgeConfig.ets` 中设置 `BRIDGE_ENABLED=true`、`BRIDGE_URL=https://服务器地址`、相同的房间与令牌。ASR、TTS、快照和桥接均通过 bearer 令牌访问；令牌只保存到私有配置和本机签名 HAP。然后重新构建，替换上板包中的 HAP，两块板都安装新包。

## 验收和回退

- HTTPS 无令牌返回 401，正确令牌可读取云状态、语音健康和桥接状态；新服务的 18080、18081 只监听回环地址。
- 提交合法静音 WAV，检查识别接口返回合法结构而不生成虚假文字；真实说话的识别率待开发板麦克风验证。
- 提交测试文本，确认得到非空、24000 Hz 单声道 S16LE PCM；真实扬声器音量与延迟待上板验证。
- live 桥接连上原 MQTT；没有传感器/执行节点回报时仍显示未知或离线。部署检查不发布设备控制消息。
- 如需回退，移除新增的 Nginx include、检查并 reload，再停止新 `studyhelper2-cloud`、`studyhelper2-voice` 服务。旧服务和原快照保留；不要删除旧目录或模型。

2026-11-14 实测：两个新服务 active/enabled，HTTPS 无令牌返回 401、正确令牌返回 200；live 桥接连接原 MQTT。中文测试“今天我们一起学习”返回 105984 字节 PCM，重采样为 16kHz WAV 后经 HTTPS 识别为“今天 我们 一起 学习”。这是合成测试音频的接口联调，不代表开发板麦克风识别率或板端延迟。原三项服务继续运行，短期 IP 证书由已有的 `snap.certbot.renew.timer` 自动续期。

## 手机 VR 网页

2026-11-14 22:39（北京时间）将源码 `0c005ab` 中的 `web-vr` 构建发布到 [原 HTTPS 站点](https://124.222.110.29/)，默认进入学习森林，另可切换学习环境舱。网页无需另外烧录到开发板。

1. B 板保持森林页面打开，点击“进入休息 / VR 模式”，确认学习观察已暂停。
2. 手机浏览器打开上述 HTTPS 站点。在“连接森林终端”中，森林服务地址填写 `https://124.222.110.29`，房间保持 `studio-01`，填写与 B 板一致的私有桥接令牌后点击“连接森林”。令牌仅保留在页面内存中，刷新后重新填写。
3. 看到新鲜的森林状态后，点击“进入手机 VR”，允许浏览器的运动与方向权限，将手机横放并装入 VR 盒子。
4. 摘下盒子后退出 VR，并在 B 板返回学习；继续任务需要手动操作。成果树数为 0 时，网页显示空的成果场地，不补造示例成果。

本机私有连接配置位于 Git 忽略的 `test-results/vr-deploy-20261114/phone-vr-connection.txt`。真实令牌及 MQTT 密码不写入网页构建或仓库。

线上浏览器检查通过：新标题与 WebGL 场景、真实令牌鉴权、B 板新鲜森林状态、390px 无横向溢出、环境舱切换，以及模拟方向事件下的双目 VR 进入和退出。验证未发送实物控制指令。手机真实传感器、权限和头显观看舒适度仍需实测。

网页根目录 `/var/www/yunlian-vr` 当前链接到 `/var/www/yunlian-vr-releases/20261114T143945Z-studyhelper2-0c005ab`。旧版本 `/var/www/yunlian-vr-releases/20261021-voice-1792557699512412461` 已保留；如需回退，核对目标目录后，将根目录符号链接原子切回旧版本即可，无需更改 API 或 MQTT 路由。服务器发布记录保存在 `/home/ubuntu/studyhelper2/vr-deployment-record.json`。
