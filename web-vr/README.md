# 云联智控 VR 网页

React、TypeScript 与 Three.js 实现三维温室、手机双目 VR、MQTT 实物控制及浏览器离线语音识别。

需要 Node.js 22.12 及以上版本：

```powershell
npm ci
npm run dev
npm test
npm run build
```

开发地址为 `http://127.0.0.1:4173/`。`npm run preview` 或 `start-vr.cmd` 使用构建后的 `dist`，请先构建。本仓库不包含预构建文件。

演示模式使用模拟数据；实物模式需填写 MQTT WebSocket 连接参数。MQTT 主题为 `gateway/sensor`、`gateway/control` 和 `gateway/state`。手机通过可达的 HTTPS 页面访问，才能使用麦克风及姿态等能力。

旁观视角示例：`?view=follow&room=studio-01`。同一房间可同步视角；房间参数不隔离现有固定硬件主题，多套硬件并用需另行设计主题隔离。

离线语音模型来源与许可见 `public/voice`，材质来源见 `public/materials/sources.json`。鸿蒙森林成长尚未接入当前温室场景；整体结构与联调计划见 [仓库首页](../README.md)。
