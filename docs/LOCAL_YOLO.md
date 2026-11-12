# 本地 YOLO 工程接入

默认视觉路径仍为 DeepSeek。新增的本地路径为：相机 JPEG → ArkTS PixelMap RGBA → Native 异步任务 → 640×640 RGB letterbox → RKNN → 原始 YOLOv8 后处理 → 行为证据 → 原有状态机与森林规则。

## 配置与模型

文件：`openharmony-app/entry/src/main/ets/service/VisionBackendConfig.ets`。

- `USE_LOCAL_YOLO=false`：保持现有云端方案。设为 `true` 后使用本地路径。
- 模型默认位于 `entry/src/main/resources/rawfile/models/study-rk3568.rknn`；产物被 Git 忽略。
- `LOCAL_YOLO_CLASSES` 必须与模型训练类别顺序一致；目前为原有七类。不能只改标签名称冒充新模型。
- 旋转值支持 0/90/180/270；实际相机方向上板校准。
- 当前只支持 batch=1、RGB 640×640、单个原始输出 `[1,4+类别数,N]` 或 `[1,N,4+类别数]`。不支持 model-zoo 多头输出或已经包含 NMS 的模型。

RKNN 转换配置见 [ai 工具说明](../ai/README.md)。目前没有新训练数据、已转换模型和厂商适配运行库；这些文件没有被空文件或示例权重替代。

## 运行库与 ABI

Native 入口为 `libstudy_yolo.so`，通过 `dlopen("librknnrt.so")` 加载厂商运行库。默认云端模式不加载 RKNN，设备没有 RKNN 也可使用云端方案。

当前 DevEco SDK 已编译并打包 **arm64-v8a、x86_64** 两种 ABI。SC3568HA 实际系统镜像、C 库、应用 ABI、驱动与 NPU 权限需要上板确认。必须取得厂商适配该系统的运行库；不能把普通 Linux/glibc 的 `.so` 直接当作 OpenHarmony/musl 可用库。当前产品配置不支持打包 `armeabi-v7a`，尚未声称支持 32 位板端镜像。

## 状态规则

本地结果不是心理专注度测量。仅单个高置信度、有效边界框参与解释；没有检测、多个结果、低分、异常输出和运行环境缺失均为 `unknown`，冻结成长计分。

现有七类中仅手机、转身和趴桌/睡眠标签映射为分心线索；站立、讨论、讲话、教师不直接判成专注或分心。未来模型确实训练了 `reading` / `writing` 后，才可把这些正向证据映射为学习状态。多人结果不会被平均成一棵树的分数。

## 生命周期与参数契约

`initialize(ArrayBuffer, classCount)`、`infer(RGBA, width, height, rowStride, rotation)`、`release()` 返回 JSON 字符串 Promise；失败 reject。`status()` 返回初始化状态。

- 模型最多 96 MiB；RGBA 最多 64 MiB，宽高 1—4096，stride 为每行字节数，包含行尾 padding。
- Buffer 在 JS 调用返回前复制到 Native；耗时预处理与推理在异步 worker 执行，worker 不操作 JS 对象。
- 同一 RKNN context 串行推理，普通在途任务最多两个；重置立即使旧代次失效，旧初始化和帧不能恢复已停止的会话。
- 图片对象、RKNN 输出、context 与动态库均有成功、异常和退出清理路径。

## 可验证范围

本机 DevEco 完整 HAP 编译、打包和签名验证生产 ABI；Linux CI 使用 C++ 内存检查及团队编写的 RKNN API 测试库验证预处理、输出、异步边界与清理。测试库的版本明确标为 `TEST-FIXTURE-NOT-NPU`，不会进入 HAP。

```bash
# Linux，有 g++ 与 Node 开发头文件时
python ai/run_native_checks.py
```

这些是工程验证，不能作为 NPU 帧率、识别准确率或实物效果的证据。真实模型数值比对、摄像头方向、NPU 权限、延时与长时间运行测试留待上板。
