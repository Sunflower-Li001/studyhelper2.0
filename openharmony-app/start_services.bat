@echo off
title StudyHelper Services Launcher
cd /d "%~dp0"

echo ============================================
echo  StudyHelper - Start server services
echo ============================================
echo.

echo [1/3] Starting Voice Service  (stt_server.py, port 8080) ...
start "StudyHelper-Voice" cmd /k "cd /d ""%~dp0"" && python stt_server.py"

echo [2/3] Starting Cloud Sync Service  (server.js, port 8081) ...
start "StudyHelper-Cloud" cmd /k "cd /d ""%~dp0cloud-server"" && node server.js"

echo [3/3] Starting YOLO Detect Service  (detect_server.py, port 8090) ...
start "StudyHelper-Detect" cmd /k "cd /d ""%~dp0"" && python detect_server.py"

echo.
echo All services started in separate windows.
echo   Voice:  http://<your-ip>:8080   (POST /asr, POST /tts, GET /health)
echo   Cloud:  http://<your-ip>:8081   (GET /api/status)
echo   Detect: http://<your-ip>:8090   (POST /detect - YOLO, needs best.onnx)
echo.
echo NOTE: if Voice window shows import errors, run:
echo   pip install flask vosk edge-tts miniaudio
echo and put a Vosk model folder named "model" next to stt_server.py
echo.
echo Detect window needs: pip install flask onnxruntime pillow ultralytics
echo.
echo Close a service window to stop that service.
pause

