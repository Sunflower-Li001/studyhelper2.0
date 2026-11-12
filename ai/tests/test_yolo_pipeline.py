import sys
import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from yolo_pipeline import letterbox, postprocess, conservative_signal, inspect_model
from convert_rknn import calibration_images


class PipelineTests(unittest.TestCase):
    def test_letterbox_preserves_ratio_and_uses_rgb_padding(self):
        rgb, transform = letterbox(Image.new('RGB', (1280, 720), (255, 0, 0)))
        self.assertEqual(rgb.shape, (640, 640, 3))
        self.assertEqual(transform, (.5, 0, 140))
        self.assertEqual(rgb[0, 0].tolist(), [114, 114, 114])
        self.assertEqual(rgb[320, 320].tolist(), [255, 0, 0])

    def test_boxes_map_back_to_original_frame(self):
        output = np.zeros((1, 11, 1), dtype=np.float32)
        output[0, :4, 0] = [320, 320, 100, 100]
        output[0, 6, 0] = .9
        detections = postprocess(output, (1280, 720), (.5, 0, 140))
        self.assertEqual(detections[0]['box'], [540, 260, 740, 460])
        self.assertEqual(detections[0]['class_name'], 'play_phone')
        self.assertEqual(conservative_signal(detections), 'distracted')

    def test_empty_or_teacher_output_never_proves_learning(self):
        output = np.zeros((1, 11, 1), dtype=np.float32)
        self.assertEqual(conservative_signal(postprocess(output, (640, 640), (1, 0, 0))), 'unknown')
        output[0, :4, 0] = [320, 320, 100, 100]
        output[0, 4, 0] = .9
        self.assertEqual(conservative_signal(postprocess(output, (640, 640), (1, 0, 0))), 'unknown')

    def test_nms_keeps_different_classes_but_suppresses_same_class_duplicates(self):
        output = np.zeros((1, 11, 3), dtype=np.float32)
        output[0, :4, :] = np.array([[320, 320, 100, 100]] * 3).T
        output[0, 6, :2] = [.9, .8]
        output[0, 5, 2] = .85
        self.assertEqual(len(postprocess(output, (640, 640), (1, 0, 0))), 2)

    def test_ambiguous_low_confidence_or_multiple_people_do_not_receive_a_state(self):
        for detections in [[{'class_name':'play_phone','score':.5}], [{'class_name':'stand','score':.95}],
                           [{'class_name':'play_phone','score':.95}] * 2]:
            self.assertEqual(conservative_signal(detections),'unknown')

    def test_raw_quantized_or_nonfinite_outputs_are_rejected(self):
        for output in [np.zeros((1, 11, 1), dtype=np.int8), np.full((1, 11, 1), np.nan), np.zeros((1, 84, 8400))]:
            with self.assertRaises(ValueError):
                postprocess(output, (640, 640), (1, 0, 0))

    def test_calibration_requires_same_image_geometry(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            image = root / 'image.png'
            Image.new('RGB', (640, 640)).save(image)
            listing = root / 'images.txt'
            listing.write_text('image.png\n', encoding='utf-8')
            self.assertEqual(len(calibration_images(listing)), 1)
            Image.new('RGB', (1280, 720)).save(image)
            with self.assertRaises(ValueError):
                calibration_images(listing)

    def test_packaged_model_matches_the_existing_seven_class_contract(self):
        model = Path(__file__).resolve().parents[2] / 'openharmony-app/best.onnx'
        report = inspect_model(model)
        self.assertEqual(list(report['outputs'].values()), [[1, 11, 8400]])
        self.assertFalse(report['npu_verified'])

    def test_a_different_seven_class_order_cannot_silently_reuse_this_decoder(self):
        import onnx
        model = onnx.load(str(Path(__file__).resolve().parents[2] / 'openharmony-app/best.onnx'))
        for entry in model.metadata_props:
            if entry.key == 'names':
                entry.value = "{0:'wrong'}"
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / 'different.onnx'
            onnx.save(model, str(target))
            with self.assertRaises(ValueError):
                inspect_model(target)


if __name__ == '__main__':
    unittest.main()
