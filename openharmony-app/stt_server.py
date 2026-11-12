"""StudyHelper speech: POST /asr accepts 16kHz mono S16LE WAV; /tts returns 24kHz mono S16LE PCM."""
import base64
import binascii
import io
import json
import os
import wave
from flask import Flask, request, jsonify
from werkzeug.exceptions import HTTPException

app = Flask(__name__)
app.config['MAX_CONTENT_LENGTH'] = 4 * 1024 * 1024
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
asr_model = None
TTS_SAMPLE_RATE = 24000


def init_asr():
    global asr_model
    try:
        from vosk import Model
        asr_model = Model(os.path.join(SCRIPT_DIR, 'model'))
        print('[ASR] ready')
    except Exception as error:
        asr_model = None
        print(f'[ASR] unavailable: {error}')


def vosk_recognize(pcm):
    from vosk import KaldiRecognizer
    recognizer = KaldiRecognizer(asr_model, 16000)
    recognizer.AcceptWaveform(pcm)
    return json.loads(recognizer.FinalResult()).get('text', '').strip()


def do_tts(text):
    import asyncio
    import edge_tts
    import miniaudio
    async def collect():
        audio = bytearray()
        async for chunk in edge_tts.Communicate(text, voice='zh-CN-XiaoxiaoNeural').stream():
            if chunk['type'] == 'audio':
                audio.extend(chunk['data'])
        return bytes(audio)
    audio = asyncio.run(collect())
    if not audio:
        raise RuntimeError('Speech provider returned no audio')
    return miniaudio.decode(audio, miniaudio.SampleFormat.SIGNED16, 1, TTS_SAMPLE_RATE).samples.tobytes()


def payload():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        raise ValueError('Expected a JSON object')
    return data


@app.errorhandler(HTTPException)
def http_error(error):
    return jsonify(code=-1, message=error.description), error.code


@app.route('/asr', methods=['POST'])
def asr():
    if asr_model is None:
        return jsonify(code=-1, message='ASR model is unavailable'), 503
    try:
        data = payload()
        if data.get('rate', 16000) != 16000 or not isinstance(data.get('audio'), str):
            raise ValueError('Expected 16000 Hz base64 WAV')
        audio = base64.b64decode(data['audio'], validate=True)
        with wave.open(io.BytesIO(audio), 'rb') as stream:
            if stream.getnchannels() != 1 or stream.getsampwidth() != 2 or stream.getframerate() != 16000 or stream.getcomptype() != 'NONE':
                raise ValueError('Expected 16kHz mono uncompressed 16-bit WAV')
            count = stream.getnframes()
            if not 1 <= count <= 16000 * 30:
                raise ValueError('Audio duration must be greater than 0 and at most 30 seconds')
            pcm = stream.readframes(count)
            if len(pcm) != count * 2:
                raise ValueError('Truncated WAV')
    except (ValueError, TypeError, binascii.Error, wave.Error, EOFError):
        return jsonify(code=-1, message='Invalid audio; expected 16kHz mono 16-bit WAV, at most 30 seconds'), 400
    try:
        return jsonify(code=0, text=vosk_recognize(pcm))
    except Exception:
        app.logger.exception('ASR failed')
        return jsonify(code=-1, message='Speech recognition failed'), 503


@app.route('/tts', methods=['POST'])
def tts():
    try:
        text = payload().get('text')
        if not isinstance(text, str) or not 1 <= len(text.strip()) <= 500:
            raise ValueError('Text must contain 1-500 characters')
    except ValueError as error:
        return jsonify(code=-1, message=str(error)), 400
    try:
        pcm = do_tts(text.strip())
        if not pcm:
            raise RuntimeError('No PCM audio')
        return jsonify(code=0, pcm=base64.b64encode(pcm).decode('ascii'))
    except Exception:
        app.logger.exception('TTS failed')
        return jsonify(code=-1, message='Speech synthesis unavailable'), 503


@app.route('/health')
def health():
    return jsonify(status='ok', asr=asr_model is not None)


if __name__ == '__main__':
    init_asr()
    app.run(host=os.getenv('VOICE_HOST', '127.0.0.1'), port=int(os.getenv('VOICE_PORT', '8080')), threaded=True)
