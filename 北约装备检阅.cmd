@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "ENGINE=%CD%\work\engine\Godot_v4.5.1-stable_win64.exe"
if not exist "%ENGINE%" (
  echo Godot 4.5.1 not found in work\engine.
  exit /b 1
)
if not exist "godot\assets\relief\geometry.nato.bin" (
  echo Missing geometry.nato.bin. See docs/52.
  exit /b 1
)
if /i "%~1"=="--check" (
  "%CD%\work\engine\Godot_v4.5.1-stable_win64_console.exe" --path "%CD%\godot" --position -32000,-32000 --windowed --resolution 1440x900 --script res://tests/nato_viewer.gd -- --check
  exit /b
)
start "" "%ENGINE%" --path "%CD%\godot" --windowed --max-fps 60 --script res://tests/nato_viewer.gd
