import argparse
from pathlib import Path
from PIL import Image
from yolo_pipeline import letterbox


def main():
    parser = argparse.ArgumentParser(description='Prepare local calibration images with the real inference letterbox transform')
    parser.add_argument('source', type=Path)
    parser.add_argument('destination', type=Path)
    args = parser.parse_args()
    source, destination = args.source.resolve(), args.destination.resolve()
    if destination == source or destination.is_relative_to(source):
        parser.error('Place generated calibration files outside the source image directory')
    if destination.exists():
        parser.error('Use a new destination directory to preserve existing data')
    paths = sorted(path for path in source.rglob('*') if path.is_file() and path.suffix.lower() in {'.jpg', '.jpeg', '.png'})
    if not paths:
        parser.error('No calibration photos found')
    destination.mkdir(parents=True)
    outputs = []
    for index, path in enumerate(paths):
        with Image.open(path) as image:
            rgb, _ = letterbox(image)
        target = destination / f'frame_{index:05d}.png'
        Image.fromarray(rgb).save(target)
        outputs.append(target.name)
    (destination / 'images.txt').write_text('\n'.join(outputs) + '\n', encoding='utf-8')
    print(f'Prepared {len(outputs)} calibration images. Keep photos and generated data private.')


if __name__ == '__main__':
    main()
