import base64
import io
from pathlib import Path
import sys
import unittest
from unittest.mock import patch
import wave
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'openharmony-app'))
import stt_server as voice
import detect_server_onnx as detection


def wav(rate=16000, channels=1):
    result = io.BytesIO()
    with wave.open(result, 'wb') as stream:
        stream.setnchannels(channels)
        stream.setsampwidth(2)
        stream.setframerate(rate)
        stream.writeframes(bytes(320 * channels))
    return base64.b64encode(result.getvalue()).decode('ascii')


class SpeechTests(unittest.TestCase):
    def setUp(self):
        self.client = voice.app.test_client()

    def test_missing_model_is_unavailable_not_a_fake_transcript(self):
        with patch.object(voice, 'asr_model', None):
            response = self.client.post('/asr', json={'audio': wav()})
        self.assertEqual(response.status_code, 503)
        self.assertNotIn('text', response.json)

    def test_valid_wav_reaches_recognizer_as_raw_pcm(self):
        with patch.object(voice, 'asr_model', object()), patch.object(voice, 'vosk_recognize', return_value='开始学习') as recognize:
            response = self.client.post('/asr', json={'audio': wav(), 'rate': 16000})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json['text'], '开始学习')
        recognize.assert_called_once_with(bytes(320))

    def test_wrong_format_truncated_base64_and_malformed_json_are_rejected(self):
        with patch.object(voice, 'asr_model', object()), patch.object(voice, 'vosk_recognize') as recognize:
            for data in [{'audio': wav(rate=8000)}, {'audio': wav(channels=2)}, {'audio': '???'}, [], {'audio': wav(), 'rate': 48000}]:
                self.assertEqual(self.client.post('/asr', json=data).status_code, 400)
            self.assertEqual(self.client.post('/asr', data='{', content_type='application/json').status_code, 400)
            self.assertEqual(self.client.post('/asr', data='x' * (4 * 1024 * 1024 + 1), content_type='application/json').status_code, 413)
            recognize.assert_not_called()

    def test_tts_validates_text_and_returns_pcm_without_server_playback(self):
        for text in [None, '', 123, 'x' * 501]:
            self.assertEqual(self.client.post('/tts', json={'text': text}).status_code, 400)
        with patch.object(voice, 'do_tts', return_value=bytes(240)) as synthesize:
            response = self.client.post('/tts', json={'text': ' 学习 '})
        synthesize.assert_called_once_with('学习')
        self.assertEqual(base64.b64decode(response.json['pcm']), bytes(240))

    def test_empty_tts_audio_is_not_reported_as_success(self):
        with patch.object(voice, 'do_tts', return_value=b''), patch.object(voice.app.logger, 'exception'):
            self.assertEqual(self.client.post('/tts', json={'text': '学习'}).status_code, 503)


class DetectTests(unittest.TestCase):
    def setUp(self):
        output = io.BytesIO()
        Image.new('RGB', (20, 10)).save(output, format='JPEG')
        self.image = base64.b64encode(output.getvalue()).decode('ascii')

    def backend(self, predictions=None, error=False):
        class Model:
            def get_inputs(self):
                return [type('Input', (), {'name': 'images'})()]

            def run(self, _, values):
                if error:
                    raise RuntimeError('Test backend failure')
                self.tensor = values['images']
                return [predictions if predictions is not None else np.zeros((1, 11, 1), np.float32)]
        return Model()

    def test_empty_model_output_cannot_prove_focus_and_preprocessing_is_real(self):
        model = self.backend()
        client = detection.create_app(model).test_client()
        response = client.post('/detect', json={'image': self.image})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json['signal'], 'unknown')
        self.assertEqual(model.tensor.shape, (1, 3, 640, 640))
        self.assertEqual(client.get('/health').json['npu_verified'], False)

    def test_phone_detection_and_image_coordinate_mapping(self):
        prediction = np.zeros((1, 11, 1), np.float32)
        prediction[0, :4, 0] = [320, 320, 100, 100]
        prediction[0, 6, 0] = .9
        response = detection.create_app(self.backend(prediction)).test_client().post('/detect', json={'image': self.image})
        self.assertEqual(response.json['signal'], 'distracted')
        self.assertEqual(response.json['dets'][0]['box'], [8.4375, 3.4375, 11.5625, 6.5625])

    def test_invalid_image_and_missing_model_do_not_return_normal(self):
        app = detection.create_app(self.backend(error=True))
        client = app.test_client()
        for payload in [{}, {'image': '???'}, [], {'image': base64.b64encode(b'not an image').decode()}]:
            response = client.post('/detect', json=payload)
            self.assertEqual(response.status_code, 400)
            self.assertEqual(response.json['signal'], 'unknown')
        with patch.object(app.logger, 'exception'):
            response = client.post('/detect', json={'image': self.image})
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json['signal'], 'unknown')


if __name__ == '__main__':
    unittest.main()
