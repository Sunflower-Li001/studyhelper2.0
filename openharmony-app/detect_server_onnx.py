"""
StudyHelper YOLO 检测服务 —— 服务器轻量版（纯 onnxruntime，无需 torch）
=====================================================================
与 detect_server.py 协议/行为完全一致，但依赖只有 flask + onnxruntime + numpy + pillow，
内存从 1GB+（torch）降到 ~600MB，适合 4核/3.4GB 云服务器。

协议:
  POST /detect   body {"image": "<jpeg base64>"}  -> {"signal": "...", "dets":[{"cls","conf"}]}
  GET  /health   -> {"status": "ok"}

类别 -> 信号映射（单人学习场景，与 PC 版一致）:
  play_phone / turn_around / stand / talking / discuss -> distracted
  sleep -> idle
  teacher -> 忽略；无检测 -> normal

模型路径可用环境变量 DETECT_MODEL 覆盖；默认使用本脚本同目录的 best.onnx。
"""

import os
import io
import base64

import numpy as np
import onnxruntime as ort
from PIL import Image
from flask import Flask, request, jsonify

MODEL_PATH = os.environ.get("DETECT_MODEL", os.path.join(os.path.dirname(__file__), "best.onnx"))
PORT = int(os.environ.get("DETECT_PORT", "8090"))
IMGSZ = 640
CONF_TH = 0.25
IOU_TH = 0.45

# best.onnx（yolov8n, 7 类）类别顺序
CLASS_NAMES = ['teacher', 'stand', 'play_phone', 'discuss', 'sleep', 'talking', 'turn_around']
DISTRACTED_CLASSES = {'play_phone', 'turn_around', 'stand', 'talking', 'discuss'}
IDLE_CLASSES = {'sleep'}

app = Flask(__name__)
session = ort.InferenceSession(MODEL_PATH, providers=['CPUExecutionProvider'])
INPUT_NAME = session.get_inputs()[0].name


def letterbox(img, size=IMGSZ, color=114):
    """保持长宽比缩放 + 灰边填充（与 yolov8 训练/推理一致）"""
    w, h = img.size
    scale = min(size / w, size / h)
    nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
    resized = img.resize((nw, nh), Image.BILINEAR)
    canvas = Image.new('RGB', (size, size), (color, color, color))
    canvas.paste(resized, ((size - nw) // 2, (size - nh) // 2))
    return canvas


def preprocess(raw_bytes):
    img = Image.open(io.BytesIO(raw_bytes)).convert('RGB')
    canvas = letterbox(img)
    arr = np.asarray(canvas, dtype=np.float32) / 255.0
    arr = arr.transpose(2, 0, 1)[None]          # (1,3,H,W)
    return np.ascontiguousarray(arr)


def nms(boxes, scores, iou_th):
    """纯 numpy NMS（boxes 为 xyxy）"""
    order = scores.argsort()[::-1]
    keep = []
    while order.size > 0:
        i = order[0]
        keep.append(int(i))
        if order.size == 1:
            break
        rest = order[1:]
        xx1 = np.maximum(boxes[i, 0], boxes[rest, 0])
        yy1 = np.maximum(boxes[i, 1], boxes[rest, 1])
        xx2 = np.minimum(boxes[i, 2], boxes[rest, 2])
        yy2 = np.minimum(boxes[i, 3], boxes[rest, 3])
        inter = np.maximum(0.0, xx2 - xx1) * np.maximum(0.0, yy2 - yy1)
        area_i = (boxes[i, 2] - boxes[i, 0]) * (boxes[i, 3] - boxes[i, 1])
        area_r = (boxes[rest, 2] - boxes[rest, 0]) * (boxes[rest, 3] - boxes[rest, 1])
        iou = inter / np.maximum(1e-9, area_i + area_r - inter)
        order = rest[iou <= iou_th]
    return keep


def infer(raw_bytes):
    """返回 [{"cls": ..., "conf": ...}, ...]"""
    x = preprocess(raw_bytes)
    out = session.run(None, {INPUT_NAME: x})[0]      # (1, 4+nc, 8400)
    pred = out[0].T                                   # (8400, 4+nc)
    cls_scores = pred[:, 4:]
    cls_ids = cls_scores.argmax(1)
    confs = cls_scores[np.arange(cls_ids.shape[0]), cls_ids]
    mask = confs > CONF_TH
    if not mask.any():
        return []
    p = pred[mask]
    ids = cls_ids[mask]
    cf = confs[mask]
    cx, cy, bw, bh = p[:, 0], p[:, 1], p[:, 2], p[:, 3]
    boxes = np.stack([cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2], axis=1)
    keep = nms(boxes, cf, IOU_TH)
    dets = []
    for k in keep:
        name = CLASS_NAMES[int(ids[k])]
        if name == 'teacher':
            continue
        dets.append({"cls": name, "conf": round(float(cf[k]), 3)})
    return dets


def merge_signal(dets):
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
        dets = infer(base64.b64decode(img_b64))
        return jsonify({"signal": merge_signal(dets), "dets": dets})
    except Exception as e:
        import traceback
        traceback.print_exc()
        return jsonify({"error": str(e)}), 500


@app.route("/health")
def health():
    return jsonify({"status": "ok", "model": MODEL_PATH})


if __name__ == "__main__":
    print("=" * 40)
    print("YOLO detect server (onnxruntime only) on port", PORT)
    print("model:", MODEL_PATH)
    print("=" * 40)
    app.run(host="0.0.0.0", port=PORT, threaded=True)


