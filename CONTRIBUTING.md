# 开发与反馈

运行环境和组件初始化见仓库 README；硬件、协议及模型准备分别见 `hardware`、`docs/BRIDGE.md`、`ai/README.md`。

提交功能或修复时，请说明触发条件、行为变化和验证范围，并执行：

```bash
node scripts/verify-software.cjs
node scripts/check-public-files.cjs
npm --prefix web-vr run build
```

涉及 ArkTS 页面或服务还需使用配套 DevEco 环境构建 `openharmony-app`。修改 MQTT、串口协议和硬件控制后应补充断线、超时及重复指令验证。

Issue 可提供软件版本、复现步骤、预期与实际结果，并标明 demo/live、系统镜像和硬件型号。日志、截图和测试样本先去除 API Key、账号密码、签名资料及个人图像。

当前需要继续验证的方向包括：单人桌面模型适配、SC3568HA NPU 运行环境、真实摄像头采样、LoRa/负载联调及手机姿态体验。硬件结果请记录测量方法和实际数值，便于复现。
