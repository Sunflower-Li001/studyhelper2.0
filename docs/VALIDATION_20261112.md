# 软件验证记录 · 2026-11-12

验证对象：StudyHelper 2.0 alpha.2 工程接入版本。SC3568HA、摄像头、LoRa 与真实负载未接入本次验证。

| 验证项 | 结果 | 证据范围 |
| --- | --- | --- |
| 鸿蒙逻辑回归 | 55 项通过 | 实际 ArkTS 服务及提取的页面方法；SDK、相机、音频、存储与网络使用替身；含 JPEG→RGBA 参数、stride、取消与释放 |
| 桥接、快照与组件联调 | 20 项通过 | 15 项桥接与跨组件检查，4 项快照 HTTP 检查，1 项实际本机 TCP/MQTT 收发；网关由测试客户端模拟 |
| 网页逻辑 | 13 项通过 | 状态、语音指令、森林数据校验及渲染数量边界 |
| 模型准备与 Python 服务 | 17 项通过 | 9 项模型契约与数值检查，8 项 ASR/TTS/CPU 检测接口测试；语音引擎和推理输出在这些单测中被替换 |
| Native Node-API | 5 项通过 | Linux 主机真实 addon 的参数、异步推理、释放、在途帧取消与初始化取消；RKNN API 由测试库提供 |
| Native C++ 内存检查 | 通过 | AddressSanitizer/UBSan：RGBA stride、四向旋转、预处理、转置输出、NMS、异常输出、初始化失败、SDK 输出/context 清理；未调用真实 NPU |
| 鸿蒙完整构建 | 通过 | DevEco/Hvigor ArkTS 与 Native 编译、HAP 打包及本机签名；HAP 包含 arm64-v8a/x86_64 的 libstudy_yolo.so，未包含测试库 |
| 三套 STM32 固件 | 通过 | 本机 Keil ARMCC V5.06 update 5 build 528，网关、采集、执行工程均 0 错误、0 警告；没有烧录 |
| 网页生产构建 | 通过 | TypeScript 检查与 Vite 构建；仍有资源体积分包提示 |
| 浏览器操作 | 通过 | 先前已验证森林接收、模拟补光状态与双目视图；学习环境舱改版另经桌面/手机、近景与只读旁观检查，见下方补充 |
| 本机真实服务 HTTP | 通过 | 统一启动语音/云快照/ONNX，Vosk 模型加载成功；16kHz 静音识别返回空文字，实际 ONNX 空白帧返回 unknown；统一退出后三个测试端口均关闭 |
| RKNN 转换预检 | 通过 | 当前 ONNX 契约与 SHA-256；converted:false、npu_verified:false；尚无匹配厂商环境的已转换模型 |

本地 `node scripts/verify-software.cjs` 合计 **105 项**；Linux CI 另执行 **5 项 Native Node-API 测试**，共 **110 项计数检查**，以及不计入数量的 C++ 内存检查程序。原始本机输出放在已忽略的 `test-results/`。

GitHub Ubuntu Runner 对功能提交 `9a5b0b1` 的上述软件流程全部通过，包括 Native、105 项回归、发布文件检查、RKNN 预检与网页构建：[实际运行记录](https://github.com/Sunflower-Li001/studyhelper2.0/actions/runs/43237763088)。鸿蒙 HAP 与 Keil 固件编译均为本机验证，未计作云端构建。

## 固件构建记录

| 工程 | Code | RO-data | RW-data | ZI-data |
| --- | ---: | ---: | ---: | ---: |
| 网关 | 20242 | 530 | 120 | 6312 |
| 采集 | 17064 | 312 | 44 | 1788 |
| 执行 | 11612 | 312 | 52 | 2700 |

单位为字节，来自 Keil Program Size 输出，不等同于设备实际运行内存峰值。复现：`./scripts/build-firmware.ps1`，可使用 `-KeilPath` 指定 UV4 路径。签名、API Key、解压语音模型、HAP、HEX 和中间文件均不上传。

## 演示截图

截图来自本机 demo 模式，7 棵成果树和环境数据均为模拟输入，不作为实物运行证明。

![软件联调界面](screenshots/forest-desktop-demo.jpg)

[手机宽度布局截图](screenshots/forest-mobile-demo.jpg)

## 补充：学习环境舱界面改版

将温室示意替换为单人学习桌与双板终端，沿用原设备通信与控制协议。通过隔离的本机无头 Chrome 验证：WebGL 场景初始化、学习场景文案、风扇按钮状态、沉浸视角、390px 无横向溢出、环境舱旁观链接与只读限制、切回森林后连接演示桥接。浏览器无未捕获页面错误；这些操作点不重复计入前述 110 项回归数量。

同时修复手机语音面板只占半列，以及环境舱旁观链接丢失场景选择的问题。网页 13 项逻辑测试、TypeScript 检查与生产构建通过，仍有原有资源分包提示。以下截图为软件演示数据，三维桌面是场景示意，不是实物复刻。

![学习环境舱桌面演示](screenshots/study-room-desktop-demo.jpg)

[手机宽度演示](screenshots/study-room-mobile-demo.jpg)

## 上板验收清单

1. 确认 SC3568HA 实际系统版本、用户态 ABI、NPU 驱动、RKNN Runtime 与应用访问权限。
2. 获取兼容系统的 RKNN 运行库并转换模型，对同一图片比较 CPU 与 RKNN 浮点/INT8 输出，核对类别、坐标、分数及相机旋转。现有七类不能提供阅读/书写正向证据；新权重需要后续授权标注数据。
3. 检查双板任务暂停、返回继续、结束、断线重连与旧消息拒绝。
4. 检查环境采集、LoRa 丢包、继电器电平与负载实际动作、限时停泵和断联保护。
5. 手机通过 HTTPS 检查姿态、麦克风权限、双目显示、佩戴舒适度和休息/学习切换。

本轮没有产生硬件准确率、帧率、端到端延迟或稳定运行时长数据；这些指标待实测后补入正式技术报告。
