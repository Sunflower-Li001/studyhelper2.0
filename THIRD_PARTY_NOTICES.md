# 开源范围与第三方资源

根目录[MIT许可证](LICENSE)适用于团队原创的业务源码、脚本、文档、YOLO模型和应用图片。第三方驱动、Vosk模型、材质贴图及其他来源文件按各自许可使用；根目录MIT许可证不替代这些许可。

| 内容 | 位置 | 许可与来源 |
| --- | --- | --- |
| STM32 HAL | `iot-firmware/*/xAPP/Drivers/STM32F1xx_HAL_Driver` | 各工程保留上游`LICENSE.txt` |
| CMSIS与STM32设备文件 | `iot-firmware/*/xAPP/Drivers/CMSIS` | 各目录保留上游许可证及文件声明 |
| Vosk中文小模型 | `web-vr/public/voice/vosk-small-cn-0.22.tar.gz` | Apache-2.0，来源、哈希与许可证见同目录`sources.json`和`LICENSE.txt` |
| 材质与环境贴图 | `web-vr/public/materials` | Poly Haven CC0，逐项来源见`sources.json` |
| npm、ohpm与Python依赖 | 包清单与锁文件 | 按各自上游许可证使用；安装目录不提交 |
| Rockchip RKNN C API头文件 | `openharmony-app/entry/src/main/cpp/third_party/rknn` | 官方v2.3.2，保留原声明与SDK许可证；不含运行库二进制 |
| YOLO ONNX模型 | `openharmony-app/best.onnx` | 团队原创，采用项目MIT许可证 |
| 应用图片与实物照片 | `openharmony-app/**/resources/**/media`、`docs/screenshots`等 | 团队原创；应用图片采用项目MIT许可证，实物照片随仓库公开展示 |
| 三块节点板硬件工程 | `hardware` | 设计文件权属按原理图及工程源文件核对，不按软件MIT许可证自动授权 |

公开源码与比赛源码附件应从同一提交版本导出。保留所用第三方文件的原始许可证和来源记录。
