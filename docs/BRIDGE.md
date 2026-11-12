# 学习环境桥接服务

2026-11-12：HTTP、MQTT 与学习森林状态的软件接口已实现。真实 SC3568HA、LoRa 与负载联动尚未验收。

## 启动

需要 Node.js 22.12 及以上。在 `openharmony-app/cloud-server` 中执行 `npm ci`，复制 `.env.example` 为 `.env`，填写自己的随机 `BRIDGE_TOKEN`，然后运行 `npm start`。令牌至少 16 字符，不能保留 `YOUR_` 占位符；不要提交 `.env`。

- `BRIDGE_MODE=demo`：模拟设备在服务内更新，不建立 MQTT 连接，不控制实物。
- `BRIDGE_MODE=live`：填写 `MQTT_URL`、账号与密码，订阅现有 `gateway/sensor`、`gateway/state`，控制消息发往 `gateway/control`。
- `BRIDGE_MODE=off`：保持原快照服务，桥接接口返回 503。
- 默认仅监听 `127.0.0.1`。开发板直连需要设置 `HOST` 为服务器的局域网地址，网页正式部署使用 HTTPS 反向代理。
- 一个服务实例管理一套现有网关和一个 `BRIDGE_ROOM`。原固件的硬件主题固定，多网关隔离不在当前实现范围。

## 接口

桥接接口均使用 `Authorization: Bearer <BRIDGE_TOKEN>`，令牌不放在 URL 中。JSON 请求最多 16 KiB；响应不缓存。

| 方法与路径 | 用途 |
| --- | --- |
| `GET /api/bridge/status` | 环境、设备、森林、指令状态及数据来源 |
| `POST /api/bridge/forest` | B 端上报森林及学习/暂停/休息状态 |
| `POST /api/bridge/control` | 手动设备控制，返回 202 后仍需等待状态回报 |
| `POST /api/bridge/demo` | 仅 demo 模式接收模拟环境及设备状态 |

森林消息示例：

```json
{"version":1,"room":"studio-01","publisherId":"board-b","sessionId":"study-1","sequence":1,"mode":"learning","focus":"unknown","totalTrees":3,"healthyTrees":2,"dormantEvents":1,"growth":0.4,"health":80,"progress":0.3}
```

`mode` 为 `idle/learning/paused/rest/finished`；`focus` 为 `learning/distracted/away/unknown`。同一 publisher 的 sequence 必须递增。growth、progress 为 0—1，health 为 0—100。接口只保留白名单字段，不传图片、姓名或任务标题。

演示输入：

```json
{"sensor":{"temp":25,"humi":50,"light":500},"devices":{"fan":false,"led":false,"pump":false}}
```

灯控示例：

```json
{"requestId":"manual-light-001","device":"led","action":true}
```

水泵启动还必须带 `confirmed:true`、`durationMs:2000`，允许时长 500—5000 ms。同一个 requestId 重发不重复执行、也不延长运行；同 ID 改内容返回 409。

## 行为与边界

- 传感器 15 秒、每个执行设备 20 秒、学习森林心跳 10 秒后过期。MQTT 断线立即清除设备有效状态；忽略 retained 旧遥测，不缓存离线控制命令。
- 指令状态从 `awaiting_report` 到 `observed`，表示收到发送之后且数值一致的 GPIO 状态回报。原固件不回传 requestId，因此这是状态观测，不能证明某条指令与回报的一一因果关系，也不能证明风扇实际转速或水流。
- 10 秒无匹配回报标记 `timed_out`；不会显示控制成功。重试同一 ID 可查询原结果；新尝试使用新 ID。
- 可选 `BRIDGE_LIGHT_POLICY=true`：学习模式、环境/执行状态有效时，低于 1000 Lux 请求开灯，高于 1400 Lux 请求关灯。中间区域保持状态；视觉证据不足不妨碍改善照明。手动灯控优先 60 秒，暂停/休息/过期时停止生成策略指令，网关本地策略继续工作。
- 网页直接向旧 MQTT 主题手动控制时，网关手动位也会阻止桥接接管。原协议没有控制来源字段，已有策略租约内的外部操作无法完全归因；完整的多控制端仲裁需上板进一步验证。
- 不自动以空气湿度或学习奖励触发水泵。服务发出限时停止指令，断线时保留停止意图；进程崩溃时依靠执行节点原有的最大运行时间保护，不能把软件计时当作物理安全证明。
- 森林实时状态只驻留内存；长期成果仍使用原有本地与云快照。

## 已验证

`npm test`：20 项通过，包括 15 项原有桥接与组件检查、4 项快照接口检查、1 项真实本机 TCP/MQTT 联调。MQTT 测试使用本机 Aedes 代理，验证 retained 历史消息隔离、HTTP 控制发出后等待 GPIO 回报、重复指令不重发与断线清除证据；网关由测试客户端模拟，不接触实物。

快照服务同步增加鉴权、JSON 边界与原子写入，配置见 [服务说明](../openharmony-app/cloud-server/README.md)。
