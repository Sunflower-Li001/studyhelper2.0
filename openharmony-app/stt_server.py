"""
studyhelper4 语音服务器
====================
纯Python

用法:
  1. pip install flask vosk edge-tts miniaudio
  2. 下载Vosk模型放在本脚本同目录 model/ 下
  3. python stt_server.py

协议:
  POST /asr  — { audio: "<base64_wav>", rate: 16000 } → { code: 0, text: "..." }
  POST /tts  — { text: "..." } → { code: 0, pcm: "<base64>" }
              pcm: 24000Hz 单声道 S16LE 裸PCM
  GET  /health — { status: "ok", asr: true/false }
"""

import os, json, base64, wave, io, traceback, tempfile
import miniaudio
from flask import Flask, request, jsonify

app = Flask(__name__)
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
VOSK_MODEL_PATH = os.path.join(SCRIPT_DIR, "model")

asr_model = None

def init_asr():
    global asr_model
    try:
        from vosk import Model, KaldiRecognizer
        if os.path.isdir(VOSK_MODEL_PATH):
            asr_model = Model(VOSK_MODEL_PATH)
            print("[ASR] OK")
        else:
            print(f"[ASR] 未找到模型目录: {VOSK_MODEL_PATH}")
    except ImportError:
        print("[ASR] pip install vosk")

def vosk_recognize(pcm):
    from vosk import KaldiRecognizer
    rec = KaldiRecognizer(asr_model, 16000)
    rec.AcceptWaveform(pcm)
    return json.loads(rec.FinalResult()).get("text", "").strip()

TTS_SAMPLE_RATE = 24000

def do_tts(text):
    """返回 24000Hz 单声道 S16LE 裸PCM，同时在电脑扬声器播放"""
    import asyncio
    import edge_tts
    mp3_bytes = bytearray()
    async def c():
        nonlocal mp3_bytes
        async for chunk in edge_tts.Communicate(text, voice="zh-CN-XiaoxiaoNeural").stream():
            if chunk["type"] == "audio":
                mp3_bytes.extend(chunk["data"])
    asyncio.run(c())
    mp3 = bytes(mp3_bytes)
    if not mp3:
        return b""
    decoded = miniaudio.decode(mp3, miniaudio.SampleFormat.SIGNED16, 1, TTS_SAMPLE_RATE)
    pcm_bytes = decoded.samples.tobytes()
    # 用系统默认播放器播 WAV（100% 可靠）
    try:
        wav_path = os.path.join(tempfile.gettempdir(), "tts_temp.wav")
        with wave.open(wav_path, "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(TTS_SAMPLE_RATE)
            wf.writeframes(pcm_bytes)
        os.startfile(wav_path)
    except Exception as e:
        print(f"[TTS] 播放失败: {e}")
    print(f"[TTS] {text[:30]}")
    return pcm_bytes

@app.route("/asr", methods=["POST"])
def asr():
    if asr_model is None:
        return jsonify({"code": -1, "message": "ASR未加载"})
    try:
        d = request.get_json()
        wav = base64.b64decode(d["audio"])
        with wave.open(io.BytesIO(wav), "rb") as wf:
            pcm = wf.readframes(wf.getnframes())
        text = vosk_recognize(pcm)
        print(f"[ASR] {text}")
        return jsonify({"code": 0, "text": text})
    except Exception as e:
        traceback.print_exc()
        return jsonify({"code": -1, "message": str(e)})

@app.route("/tts", methods=["POST"])
def tts():
    try:
        text = request.get_json().get("text", "").strip()
        if not text:
            return jsonify({"code": -1, "message": "text为空"})
        pcm = do_tts(text)
        if len(pcm) > 0:
            print(f"[TTS] {text[:30]}... ({len(pcm)}B PCM)")
            return jsonify({"code": 0, "pcm": base64.b64encode(pcm).decode("utf-8")})
        else:
            print(f"[TTS] {text[:30]}... (播放完成)")
            return jsonify({"code": 0, "pcm": ""})
    except Exception as e:
        traceback.print_exc()
        return jsonify({"code": -1, "message": str(e)})

@app.route("/health")
def health():
    return jsonify({"status": "ok", "asr": asr_model is not None})

if __name__ == "__main__":
    print("=" * 40)
    init_asr()
    import socket
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
    except:
        ip = "127.0.0.1"
    finally:
        s.close()
    print(f"服务器: http://{ip}:8080")
    print("=" * 40)
    app.run(host="0.0.0.0", port=8080, threaded=True)
