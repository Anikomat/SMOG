@echo off
setlocal
set "script=%~dp0..\..\work\portraits\launch.py"
set "runner=C:\AI\ComfyUI\ComfyUI_windows_portable\python_embeded\python.exe"
set "opts=--open"
if /i "%~1"=="--no-browser" set "opts="
echo SMOG / CARD STUDIO
echo Keep this window open while using ComfyUI. Press Ctrl+C to stop.
if not exist "%runner%" (
  echo Missing ComfyUI at %runner%
  if defined opts pause
  exit /b 1
)
if not exist "%script%" (
  echo Keep this folder inside your SMOG project.
  if defined opts pause
  exit /b 1
)
"%runner%" -s -B -X utf8 "%script%" --editor --catalogue "%~dp0." %opts%
set "result=%errorlevel%"
if not "%result%"=="0" if defined opts pause
exit /b %result%
