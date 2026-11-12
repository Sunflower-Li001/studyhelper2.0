"""Compatibility entry point for the shared ONNX CPU reference service."""
import os
from detect_server_onnx import app

if __name__ == '__main__':
    app.run(host=os.getenv('DETECT_HOST', '127.0.0.1'), port=int(os.getenv('DETECT_PORT', '8090')), threaded=True)
