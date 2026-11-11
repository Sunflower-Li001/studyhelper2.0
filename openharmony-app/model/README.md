# Python 语音模型

Python 服务期望模型位于当前 `model` 目录中。网页已携带相同的 Vosk 中文小模型，可直接复用其压缩包，避免重复保存解压数据。

在 `openharmony-app` 目录执行：

```powershell
python -m tarfile -e ../web-vr/public/voice/vosk-small-cn-0.22.tar.gz .
python stt_server.py
```

解压后应存在 `model/am/final.mdl`、`model/graph/Gr.fst` 和 `model/conf/model.conf`。模型文件由 `.gitignore` 排除。

模型：`vosk-model-small-cn-0.22`，Apache-2.0。来源、哈希与许可证见同目录的 `sources.json`、`LICENSE.txt`。导出时已逐文件核对：压缩包内 14 个文件与原 StudyHelper `model` 目录完全一致。
