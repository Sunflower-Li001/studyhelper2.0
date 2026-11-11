"""
StudyHelper YOLO 检测服务（本机调试版，依赖 torch，内存 1GB+）
============================================================
线上部署用 detect_server_onnx.py（纯 onnxruntime，内存 ~56MB），两者协议一致。

接收板子发来的 JPEG 帧（base64），用 best.onnx（yolov8n, 7 类课堂行为）做 CPU 推理，
返回检测结果与融合后的四档信号。

协议:
  POST /detect
    body: {"image": "<jpeg base64>"}   (Content-Type: application/json)
    -> { "signal": "normal|distracted|idle",
         "dets": [ {"cls": "play_phone", "conf": 0.87}, ... ] }

类别 -> 信号映射（单人学习场景）:
  play_phone / turn_around / stand / talking / discuss -> distracted
  sleep -> idle
  teacher -> 忽略（课堂场景，单人用不到）
  无任何检测 -> normal（模型无"正常学习"类，无异常即专注）

启动: python detect_server.py   (端口 8090)
依赖: pip install flask onnxruntime pillow
"""

import base64
import io
import json
from pathlib import Path

import numpy as np
from flask import Flask, request, jsonify
from PIL import Image
from ultralytics import YOLO

MODEL_PATH = str(Path(__file__).resolve().with_name("best.onnx"))
PORT = 8090

# 单人学习场景的类别 -> 信号映射
DISTRACTED_CLASSES = {"play_phone", "turn_around", "stand", "talking", "discuss"}
IDLE_CLASSES = {"sleep"}

app = Flask(__name__)
model = YOLO(MODEL_PATH)


def merge_signal(dets):
    """多目标检测结果 -> 整帧一个信号。优先级: distracted > idle > normal。"""
    for d in dets:
        if d["cls"] in DISTRACTED_CLASSES:
            return "distracted"
    for d in dets:
        if d["cls"] in IDLE_CLASSES:
            return "idle"
    return "normal"


@app.route("/detect", methods=["POST"])
def detect():
    try:
        body = request.get_json(force=True)
        img_b64 = (body or {}).get("image", "")
        if not img_b64:
            return jsonify({"error": "missing image"}), 400
        raw = base64.b64decode(img_b64)
        img = Image.open(io.BytesIO(raw)).convert("RGB")
        arr = np.array(img)
        results = model.predict(source=arr, imgsz=640, conf=0.25, verbose=False)
        dets = []
        for res in results:
            names = res.names
            for box in res.boxes:
                cls_id = int(box.cls)
                cls_name = names[cls_id]
                if cls_name == "teacher":
                    continue  # 单人场景忽略老师类
                dets.append({"cls": cls_name, "conf": round(float(box.conf), 3)})
        signal = merge_signal(dets)
        return jsonify({"signal": signal, "dets": dets})
    except Exception as e:
        import traceback
        traceback.print_exc()
        return jsonify({"error": str(e)}), 500


@app.route("/health")
def health():
    return jsonify({"status": "ok", "model": MODEL_PATH})


if __name__ == "__main__":
    print("=" * 40)
    print("YOLO detect server on port", PORT)
    print("model:", MODEL_PATH)
    print("=" * 40)
    app.run(host="0.0.0.0", port=PORT, threaded=True)

