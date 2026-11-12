# 第三方资源说明

本说明记录随源码保留的依赖与素材信息，不为整个仓库新增统一的开源许可证。

| 内容 | 位置 | 许可与来源 |
| --- | --- | --- |
| STM32 HAL | `iot-firmware/*/xAPP/Drivers/STM32F1xx_HAL_Driver` | 各工程保留原 `LICENSE.txt`，以原文件为准 |
| CMSIS 与 STM32 设备文件 | `iot-firmware/*/xAPP/Drivers/CMSIS` | 保留 CMSIS 与设备目录的原许可证及源文件声明 |
| Vosk 中文小模型 | `web-vr/public/voice/vosk-small-cn-0.22.tar.gz` | Apache-2.0；来源与哈希见同目录 `sources.json`，许可见 `LICENSE.txt` |
| 材质和环境贴图 | `web-vr/public/materials` | Poly Haven CC0，逐项来源见 `sources.json` |
| npm、ohpm 与 Python 依赖 | 各组件包清单及锁文件 | 按各自上游许可证使用 |
| Rockchip RKNN C API 头文件 | `openharmony-app/entry/src/main/cpp/third_party/rknn` | 官方 v2.3.2，保留原声明与 SDK 许可证；来源和哈希见该目录 README，不含运行库二进制 |
| 原 YOLO ONNX 模型 | `openharmony-app/best.onnx` | 原项目对照实验资源；上游权重、训练数据与再分发许可仍需团队核实 |

导出时省略未被 Keil 工程引用的 CMSIS 示例、测试和工具，保留编译所需源文件、头文件、启动文件及许可证。硬件与原项目图像资源沿用已有文件，正式公开发布或商业使用前应由团队核对其权属与许可。
