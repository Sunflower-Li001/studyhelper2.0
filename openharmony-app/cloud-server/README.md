# 森林快照与环境桥接服务

使用 Node.js 22.12 或以上版本；测试使用 Node 24。在当前目录执行：

```powershell
npm ci
Copy-Item .env.example .env
# 在 .env 中填写随机 BRIDGE_TOKEN（至少 16 字符），再启动
npm start
```

默认 `127.0.0.1:8081`。`BRIDGE_MODE=demo` 不连接实物；`live` 模式需要真实 MQTT 地址与账号。详细协议见 [环境桥接](../../docs/BRIDGE.md)。依赖 Aedes 仅用于本机自动测试，不作为生产消息服务启动。

开发板直连时把 `HOST` 设置为 PC 的局域网地址；非回环地址强制要求令牌。公网部署通过 HTTPS 反向代理，只向业务需要的网络开放服务。快照目录可由 `DATA_DIR` 指定，默认 `data/`，不提交 Git。

## 快照接口

除 `/health` 外，配置令牌后都需要 `Authorization: Bearer <CLOUD_TOKEN>`。未单独设置 `CLOUD_TOKEN` 时复用 `BRIDGE_TOKEN`；仅限本机调试的 off 模式允许不设置令牌。

| 方法与路径 | 用途 |
| --- | --- |
| `GET /health` | 最小进程健康检查，不返回业务数据 |
| `GET /api/status` | 鉴权后的服务状态 |
| `POST /api/save/:deviceId` | 保存 ForestSnapshot，返回 id |
| `GET /api/load/:deviceId` | 读取最近一份快照，无记录返回 404 |
| `GET /api/list/:deviceId` | 按时间倒序列出快照 |

设备 ID 为 1—64 位英文字母、数字、下划线或连字符。快照请求最大 1 MiB，最多 100 条记录，校验非负整数、专注比例与字段类型。原子写入，每个设备保留最近 50 份；额外字段不会写入，响应禁止缓存。

鸿蒙客户端在 `LocalDeploymentConfig.ets` 填写 `CLOUD_HOST`，在 `LocalBridgeConfig.ets` 填写 `CLOUD_API_TOKEN`；留空时复用 `BRIDGE_TOKEN`。本机配置均被 Git 忽略。

语音使用独立 Python 服务的 `/asr` 与 `/tts`，Node 的旧 `/api/stt` 返回 503，防止缺少引擎时生成虚假识别结果。

## 检查

```powershell
npm test
```

覆盖桥接策略、HTTP 快照、请求边界及真实本机 TCP/MQTT 收发。所有设备输入来自测试夹具，不连接真实网关。
