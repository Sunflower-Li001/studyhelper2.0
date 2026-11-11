@echo off
setlocal
cd /d "%~dp0"
if not exist "dist\index.html" goto missing_site
where.exe node.exe >nul 2>nul
if errorlevel 1 goto missing_node
set "PORT=4173"
echo Open http://127.0.0.1:4173/ in your browser.
echo Keep this window open. Press Ctrl+C to stop.
node "scripts\serve.mjs"
if errorlevel 1 pause
exit /b
:missing_site
echo Extract the complete package before starting.
pause
exit /b 1
:missing_node
echo Install Node.js, then run this file again.
pause
exit /b 1
