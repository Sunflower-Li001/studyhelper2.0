"""Optional CPU YOLO reference service. Empty/ambiguous detections return unknown."""
import base64
import binascii
import io
import os
from pathlib import Path
import sys
import threading
import numpy as np
from PIL import Image, UnidentifiedImageError
from flask import Flask, request, jsonify
from werkzeug.exceptions import HTTPException
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'ai'))
from yolo_pipeline import letterbox, postprocess, conservative_signal, inspect_model

MODEL_PATH = Path(os.getenv('DETECT_MODEL', Path(__file__).with_name('best.onnx')))


def create_app(session=None):
    app = Flask(__name__)
    app.config['MAX_CONTENT_LENGTH'] = 7 * 1024 * 1024
    lock = threading.Lock()
    def backend():
        nonlocal session
        with lock:
            if session is None:
                import onnxruntime as ort
                inspect_model(MODEL_PATH)
                session = ort.InferenceSession(str(MODEL_PATH), providers=['CPUExecutionProvider'])
        return session

    @app.errorhandler(HTTPException)
    def http_error(error):
        return jsonify(error=error.description, signal='unknown'), error.code

    @app.route('/detect', methods=['POST'])
    def detect():
        try:
            data = request.get_json(silent=True)
            if not isinstance(data, dict) or not isinstance(data.get('image'), str):
                raise ValueError('Expected base64 image')
            raw = base64.b64decode(data['image'], validate=True)
            if not raw or len(raw) > 5 * 1024 * 1024:
                raise ValueError('Image size exceeded')
            with Image.open(io.BytesIO(raw)) as image:
                if image.format not in {'JPEG', 'PNG'} or not 1 <= min(image.size) or max(image.size) > 4096:
                    raise ValueError('Expected JPEG/PNG up to 4096 pixels per side')
                size = image.size
                rgb, transform = letterbox(image)
        except (ValueError, TypeError, binascii.Error, UnidentifiedImageError, OSError, Image.DecompressionBombError):
            return jsonify(error='Invalid JPEG/PNG image', signal='unknown'), 400
        try:
            model = backend()
            tensor = np.ascontiguousarray((rgb.astype(np.float32) / 255).transpose(2, 0, 1)[None])
            output = model.run(None, {model.get_inputs()[0].name: tensor})
            if len(output) != 1:
                raise ValueError('Unexpected output count')
            detections = postprocess(output[0], size, transform)
            return jsonify(signal=conservative_signal(detections), backend='onnxruntime_cpu',
                           dets=[dict(cls=d['class_name'], conf=d['score'], box=d['box']) for d in detections])
        except Exception:
            app.logger.exception('CPU detection unavailable')
            return jsonify(error='Model inference unavailable', signal='unknown'), 503

    @app.route('/health')
    def health():
        try:
            backend()
            return jsonify(status='ok', backend='onnxruntime_cpu', npu_verified=False)
        except Exception:
            return jsonify(status='unavailable', backend='onnxruntime_cpu', npu_verified=False), 503
    return app


app = create_app()
if __name__ == '__main__':
    app.run(host=os.getenv('DETECT_HOST', '127.0.0.1'), port=int(os.getenv('DETECT_PORT', '8090')), threaded=True)
