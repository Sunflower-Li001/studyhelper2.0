"""Run native CPU/ABI tests on Linux. The fixture library is not a Rockchip runtime."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
if sys.platform != 'linux':
    raise SystemExit('Native host execution is tested on Linux CI; Windows uses the actual HarmonyOS build.')
build = root / 'ai/artifacts/native-tests'
build.mkdir(parents=True, exist_ok=True)
cpp = root / 'openharmony-app/entry/src/main/cpp'
tests = root / 'ai/native_tests'
include = cpp / 'third_party/rknn'
node = Path(shutil.which('node')).resolve()
headers = node.parent.parent / 'include/node'
if not (headers / 'node_api.h').exists():
    headers = Path('/usr/include/node')
if not (headers / 'node_api.h').exists():
    raise SystemExit('Node development headers are required for the host ABI test')


def run(arguments, **options):
    subprocess.run([str(value) for value in arguments], cwd=root, check=True, **options)


common = ['g++', '-std=c++17', '-O1', '-g', '-Wall', '-Wextra', '-pthread', '-I' + str(cpp), '-I' + str(include)]
runtime = build / 'librknnrt.so'
run(common + ['-fPIC', '-shared', tests / 'fake_rknn.cpp', '-o', runtime])
core = build / 'core-test'
run(common + ['-fsanitize=address,undefined', tests / 'core_test.cpp', cpp / 'vision_core.cpp', cpp / 'rknn_backend.cpp', '-ldl', '-o', core])
run([core, runtime])
addon = build / 'study-yolo.node'
run(common + ['-fPIC', '-shared', '-I' + str(tests / 'include'), '-I' + str(headers), cpp / 'napi_init.cpp', cpp / 'vision_core.cpp', cpp / 'rknn_backend.cpp', '-ldl', '-o', addon])
environment = dict(os.environ, STUDY_NATIVE_TEST_ADDON=str(addon), LD_LIBRARY_PATH=str(build) + ':' + os.environ.get('LD_LIBRARY_PATH', ''))
run([node, '--test', tests / 'addon.test.cjs'], env=environment)
