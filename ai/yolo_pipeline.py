"""Offline reference pipeline for the existing seven-class YOLOv8 model.

The active Harmony app still uses its existing vision path. This module is a
numerical reference for later RKNN integration, not an on-board NPU backend.
"""
import argparse
import ast
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

CLASSES = ('teacher', 'stand', 'play_phone', 'discuss', 'sleep', 'talking', 'turn_around')
SIZE = 640


def letterbox(image):
    image = image.convert('RGB')
    width, height = image.size
    if width < 1 or height < 1:
        raise ValueError('Image has no pixels')
    scale = min(SIZE / width, SIZE / height)
    new_width, new_height = max(1, round(width * scale)), max(1, round(height * scale))
    left, top = (SIZE - new_width) // 2, (SIZE - new_height) // 2
    canvas = Image.new('RGB', (SIZE, SIZE), (114, 114, 114))
    canvas.paste(image.resize((new_width, new_height), Image.Resampling.BILINEAR), (left, top))
    return np.asarray(canvas, dtype=np.uint8), (scale, left, top)


def postprocess(output, original_size, transform, confidence=.25, iou=.45):
    output = np.asarray(output)
    if output.ndim != 3 or output.shape[0] != 1 or output.shape[1] != 4 + len(CLASSES) or not 1 <= output.shape[2] <= 20000:
        raise ValueError('Expected one raw YOLOv8 output [1,11,N]; optimized multi-head model-zoo outputs need a different decoder')
    if output.dtype.kind != 'f' or not np.isfinite(output).all():
        raise ValueError('Outputs must be finite floating point; raw INT8 requires SDK dequantization first')
    if not 0 < confidence < 1 or not 0 < iou < 1:
        raise ValueError('Invalid detection thresholds')
    width, height = original_size
    scale, left, top = transform
    if min(width, height, scale) <= 0:
        raise ValueError('Invalid image transform')
    prediction = output[0].T
    scores = prediction[:, 4:]
    if (scores < 0).any() or (scores > 1).any():
        raise ValueError('Class scores are outside the expected 0–1 range')
    labels = scores.argmax(axis=1)
    best = scores[np.arange(len(scores)), labels]
    candidates = np.flatnonzero((best >= confidence) & (prediction[:, 2] > 0) & (prediction[:, 3] > 0))
    candidates = candidates[np.argsort(-best[candidates], kind='stable')[:500]]
    boxes = np.empty((len(prediction), 4), dtype=np.float32)
    boxes[:, 0] = prediction[:, 0] - prediction[:, 2] / 2
    boxes[:, 1] = prediction[:, 1] - prediction[:, 3] / 2
    boxes[:, 2] = prediction[:, 0] + prediction[:, 2] / 2
    boxes[:, 3] = prediction[:, 1] + prediction[:, 3] / 2
    kept = []
    while len(candidates) and len(kept) < 100:
        index = int(candidates[0])
        kept.append(index)
        rest = candidates[1:]
        if not len(rest):
            break
        intersection = np.maximum(0, np.minimum(boxes[index, 2:], boxes[rest, 2:]) - np.maximum(boxes[index, :2], boxes[rest, :2])).prod(axis=1)
        area = (boxes[index, 2:] - boxes[index, :2]).prod()
        areas = (boxes[rest, 2:] - boxes[rest, :2]).prod(axis=1)
        overlap = intersection / np.maximum(area + areas - intersection, 1e-9)
        candidates = rest[(labels[rest] != labels[index]) | (overlap <= iou)]
    result = []
    for index in kept:
        box = boxes[index].copy()
        box[[0, 2]] = np.clip((box[[0, 2]] - left) / scale, 0, width)
        box[[1, 3]] = np.clip((box[[1, 3]] - top) / scale, 0, height)
        if box[2] <= box[0] or box[3] <= box[1]:
            continue
        result.append({'class_id': int(labels[index]), 'class_name': CLASSES[labels[index]],
                       'score': float(best[index]), 'box': box.tolist()})
    return result


def conservative_signal(detections):
    # These weights have no reading/writing class, so they cannot prove learning.
    if len(detections) != 1:
        return 'unknown'
    detection = detections[0]
    return 'distracted' if detection['score'] >= .7 and detection['class_name'] in {'play_phone', 'turn_around', 'sleep'} else 'unknown'


def inspect_model(path):
    import onnx
    path = Path(path)
    model = onnx.load(str(path), load_external_data=False)
    onnx.checker.check_model(model)
    shape = lambda tensor: [d.dim_value if d.HasField('dim_value') else d.dim_param for d in tensor.type.tensor_type.shape.dim]
    inputs = {item.name: shape(item) for item in model.graph.input}
    outputs = {item.name: shape(item) for item in model.graph.output}
    if list(inputs.values()) != [[1, 3, 640, 640]] or list(outputs.values()) != [[1, 11, 8400]]:
        raise ValueError('This preparation tool is for the existing seven-class [1,11,8400] model only')
    metadata = {item.key: item.value for item in model.metadata_props}
    try:
        stored = ast.literal_eval(metadata.get('names', 'None'))
        labels = [stored[index] if index in stored else stored[str(index)] for index in range(7)] if isinstance(stored, dict) else stored
    except (ValueError, SyntaxError, KeyError, TypeError) as error:
        raise ValueError('Invalid model class metadata') from error
    if labels != list(CLASSES):
        raise ValueError('Model class order does not match the seven-class decoder')
    return {'model': path.name, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
            'inputs': inputs, 'outputs': outputs, 'classes': list(CLASSES),
            'backend': 'offline_inspection', 'npu_verified': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--model', type=Path, default=Path(__file__).resolve().parents[1] / 'openharmony-app/best.onnx')
    parser.add_argument('--image', type=Path)
    parser.add_argument('--raw-output', type=Path)
    args = parser.parse_args()
    result = inspect_model(args.model)
    if args.image:
        import onnxruntime as ort
        with Image.open(args.image) as image:
            size = image.size
            rgb, transform = letterbox(image)
        tensor = np.ascontiguousarray((rgb.astype(np.float32) / 255).transpose(2, 0, 1)[None])
        session = ort.InferenceSession(str(args.model), providers=['CPUExecutionProvider'])
        outputs = session.run(None, {session.get_inputs()[0].name: tensor})
        if len(outputs) != 1:
            raise ValueError('Unexpected number of model outputs')
        detections = postprocess(outputs[0], size, transform)
        result.update(backend='onnxruntime_cpu', detections=detections, signal=conservative_signal(detections))
        if args.raw_output:
            args.raw_output.parent.mkdir(parents=True, exist_ok=True)
            np.save(args.raw_output, outputs[0], allow_pickle=False)
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
