"""Gunicorn entry: initialize one shared Vosk model in each worker."""
from stt_server import app, init_asr

init_asr()
