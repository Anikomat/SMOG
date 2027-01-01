@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "DRIVER=vulkan"
set "METHOD=mobile"
set "CHECK="
set "EXERCISE="
:args
if "%~1"=="" goto run
if /i "%~1"=="--status" goto status
if /i "%~1"=="dx12" set "DRIVER=d3d12"
if /i "%~1"=="--opengl" set "DRIVER=opengl3"
if /i "%~1"=="--defcon-test" set "EXERCISE=--script res://tests/defcon_ui.gd"
if /i "%~1"=="--check-launch" set "CHECK=1"
shift
goto args

:run
if /i "%DRIVER%"=="opengl3" set "METHOD=gl_compatibility"
set "ENGINE=%CD%\work\engine\Godot_v4.5.1-stable_win64.exe"
set "GAME=%CD%\work\engine\SMOG.exe"
if not exist "%ENGINE%" (
  echo Godot 4.5.1 not found in work\engine.
  if not defined CHECK pause
  exit /b 1
)
set "NEED_IMPORT="
if not exist "godot\.godot\imported\field.fnt-*.fontdata" set "NEED_IMPORT=1"
rem Godot folds glyphs.png into the BMFont. There is no separate glyphs.ctex.
rem Also recognize an older font at the same path after a source update.
set "FONT_CURRENT="
for /f %%H in ('%SystemRoot%\System32\certutil.exe -hashfile godot\assets\field.fnt MD5 2^>nul ^| %SystemRoot%\System32\findstr.exe /R /I /X "[0-9a-f][0-9a-f]*"') do (
  findstr /I /L /C:"%%H" "godot\.godot\imported\field.fnt-*.md5" >nul 2>nul
  if not errorlevel 1 set "FONT_CURRENT=1"
)
if not defined FONT_CURRENT set "NEED_IMPORT=1"
if not exist "godot\.godot\imported\briefing.fnt-*.fontdata" set "NEED_IMPORT=1"
for %%A in (army mounts marchers chips portraits air_wings air_defence era_mounts) do if not exist "godot\.godot\imported\%%A.png-*.ctex" set "NEED_IMPORT=1"
if exist "godot\native\smog.gdextension" (
  findstr /L /C:"res://native/smog.gdextension" "godot\.godot\extension_list.cfg" >nul 2>nul
  if errorlevel 1 set "NEED_IMPORT=1"
) else if exist "godot\.godot\extension_list.cfg" (
  findstr /L /C:"res://native/smog.gdextension" "godot\.godot\extension_list.cfg" >nul 2>nul
  if not errorlevel 1 set "NEED_IMPORT=1"
)
if defined NEED_IMPORT (
  start "" /wait "%ENGINE%" --headless --path "%CD%\godot" --import
  if errorlevel 1 exit /b 1
)
if not exist "%GAME%" (
  copy /b "%ENGINE%" "%GAME%" >nul
  if errorlevel 1 exit /b 1
)
rem The main scene already defaults to 3D. Forward optional game flags unchanged.
set "OPTIONS=--rendering-method %METHOD% --rendering-driver %DRIVER% %EXERCISE%"
if defined CHECK (
  start "" /wait /b "%GAME%" --path "%CD%\godot" %OPTIONS% --quit-after 60 --log-file "%CD%\work\battlefield\launch-%DRIVER%.log" -- %*
  if errorlevel 1 exit /b 1
  exit /b 0
)
start "" "%GAME%" --path "%CD%\godot" %OPTIONS% -- %*
exit /b %errorlevel%

:status
set "PYTHON=%USERPROFILE%\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe"
if not exist "%PYTHON%" set "PYTHON=python"
for %%S in (positions gunnery approach field tempo economy doctrine) do (
  "%PYTHON%" -X utf8 -B "work\%%S\status.py"
  if errorlevel 1 exit /b 1
  echo.
)
exit /b 0
