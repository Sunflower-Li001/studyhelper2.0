"""Prepare an RK3568 model. Actual conversion requires a vendor-compatible RKNN-Toolkit2 installation."""
import argparse
import json
from pathlib import Path
from PIL import Image
from yolo_pipeline import inspect_model


def calibration_images(path):
    paths = []
    for line in Path(path).read_text('utf-8').splitlines():
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        image = Path(line.strip())
        if not image.is_absolute():
            image = Path(path).resolve().parent / image
        if any(char.isspace() for char in str(image)):
            raise ValueError('Use calibration paths without whitespace in the conversion environment')
        with Image.open(image) as value:
            if value.size != (640, 640):
                raise ValueError('Calibration images must use the same 640x640 letterbox preprocessing')
            value.verify()
        paths.append(str(image.resolve()))
    if not paths:
        raise ValueError('Calibration list is empty')
    return paths


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--model', type=Path, default=Path(__file__).resolve().parents[1] / 'openharmony-app/best.onnx')
    parser.add_argument('--output', type=Path, default=Path(__file__).resolve().parent / 'artifacts/best-rk3568.rknn')
    parser.add_argument('--int8', action='store_true')
    parser.add_argument('--calibration', type=Path)
    parser.add_argument('--check-only', action='store_true')
    args = parser.parse_args()
    report = inspect_model(args.model)
    samples = calibration_images(args.calibration) if args.int8 and args.calibration else []
    if args.int8 and not samples:
        parser.error('--int8 requires a representative --calibration list')
    report.update(target='rk3568', int8=args.int8, calibration_images=len(samples), converted=False)
    if args.check_only:
        report['status'] = 'preflight_passed_only'
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return
    try:
        from rknn.api import RKNN
    except ImportError as error:
        raise SystemExit('RKNN-Toolkit2 is not installed here. Use the vendor-compatible Linux conversion environment; see ai/README.md.') from error
    if args.output.exists():
        raise FileExistsError('Refusing to overwrite an existing RKNN model')
    args.output.parent.mkdir(parents=True, exist_ok=True)
    dataset = args.output.parent / 'calibration-paths.local.txt'
    if samples:
        dataset.write_text('\n'.join(samples) + '\n', encoding='utf-8')
    runtime = RKNN(verbose=False)
    try:
        runtime.config(mean_values=[[0, 0, 0]], std_values=[[255, 255, 255]], target_platform='rk3568')
        for stage, code in [('load', runtime.load_onnx(model=str(args.model))),
                            ('build', None), ('export', None)]:
            if stage == 'build':
                code = runtime.build(do_quantization=args.int8, dataset=str(dataset) if samples else None)
            elif stage == 'export':
                code = runtime.export_rknn(str(args.output))
            if code != 0:
                raise RuntimeError(f'RKNN {stage} failed: {code}')
        report.update(converted=True, status='converted_not_board_verified')
        args.output.with_suffix('.conversion.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print(json.dumps(report, ensure_ascii=False, indent=2))
    finally:
        runtime.release()


if __name__ == '__main__':
    main()
