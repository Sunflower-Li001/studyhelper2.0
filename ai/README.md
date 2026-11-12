# YOLO / RK3568 上板准备

默认使用现有 DeepSeek 视觉链路，已新增可选的 ArkTS → Native → RKNN 工程接入，详见 [接入说明](../docs/LOCAL_YOLO.md)。本目录提供离线参考、转换预检、CPU 服务回归与 Native 主机测试；尚未在开发板上运行 NPU。

## 现在已完成

- 读取现有 ONNX，校验固定输入 `[1,3,640,640]`、原始输出 `[1,11,8400]` 与 SHA-256。
- 统一 RGB、640×640 letterbox、114 灰边；CPU 使用 NCHW/0—1 浮点输入，RKNN 侧准备 HWC uint8 与对应 mean/std 配置。
- 参考后处理实现置信度筛选、按类别 NMS、边界裁剪、原图坐标还原和异常输出校验。
- 仅单个高分手机/转身/趴桌标签作为分心线索；不将空检测、多人或 `teacher` 解释为学习；现有七类权重没有阅读/书写类别。模型标签只是检测线索，不能直接证明心理专注或睡眠。
- 准备 RK3568 浮点及 INT8 转换入口、校准图生成和工具检查；不会覆盖已有 `.rknn`。

## 运行

在仓库根目录：

```powershell
python -m pip install -r ai/requirements.txt
python -m unittest discover -s ai/tests -v
python ai/yolo_pipeline.py
python ai/yolo_pipeline.py --image 你自己的测试图片.jpg --raw-output ai/artifacts/reference.npy
python ai/convert_rknn.py --check-only
```

`--check-only` 输出 `converted:false`、`npu_verified:false`。图像推理使用 ONNX Runtime CPU，并明确记录 backend；不能将其作为板端性能或 NPU 验证。

## 获得厂商 SDK 后的转换

先向视美泰确认实际系统镜像、用户态 ABI、NPU 驱动和适配 OpenHarmony 的 RKNN Runtime 版本，再建立匹配的 Linux 转换环境。当前电脑没有 RKNN-Toolkit2；本轮没有生成或运行 `.rknn`，也没有伪造运行库接口。

```bash
# 先做未量化的数值基线
python ai/convert_rknn.py --output ai/artifacts/best-rk3568-fp.rknn
# 校准照片应来自实际单人桌面机位，使用私有目录
python ai/prepare_calibration.py ai/private_data/calibration ai/artifacts/calibration
python ai/convert_rknn.py --int8 --calibration ai/artifacts/calibration/images.txt --output ai/artifacts/best-rk3568-int8.rknn
```

转换工具可能因算子、版本或运行库匹配失败，失败应保留原始错误，不能视为成功。当前模型是原始单输出 YOLOv8；瑞芯微 model-zoo 示例使用优化后的多输出模型，两种后处理不能混用。板端要比较同一图片的检测类别、坐标、分数以及量化前后变化，再测包含预处理、NPU 和后处理的完整耗时。

## 数据与验收

现有课堂模型已有单人漏检证据，模型搬到板上不会自动补足数据能力。后续采集应覆盖阅读、书写、操作手机、偏离桌面、趴桌、人员离开、遮挡、暗光和多人干扰，并以可见行为标注。训练、验证和测试按人员/拍摄会话划分，避免相邻视频帧同时进入训练和测试。

尚未提供这些授权标注数据，因此本轮不训练新权重、不报告准确率。原图、校准图、输出数组和模型产物放在已忽略的 `ai/private_data`、`ai/artifacts` 中；不要提交带人物的私有数据。

参考：[瑞芯微 RKNN-Toolkit2](https://github.com/airockchip/rknn-toolkit2)、[官方 YOLOv8 示例与输出说明](https://github.com/airockchip/rknn_model_zoo/tree/main/examples/yolov8)。
