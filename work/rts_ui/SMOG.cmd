@echo off
setlocal
cd /d "%~dp0..\.." || exit /b 1
set "EXE=%CD%\work\engine\Godot_v4.5.1-stable_win64.exe"
if not exist "%EXE%" (
    echo Install the Godot 4.5.1 Windows build in work\engine first.
    pause
    exit /b 1
)
if not exist "godot\.godot\imported\field.fnt-*.fontdata" (
    start "" /wait "%EXE%" --headless --path "%CD%\godot" --import
    if errorlevel 1 exit /b 1
)
start "" "%EXE%" --path "%CD%\godot" --rendering-method gl_compatibility --maximized --script ../work/rts_ui/entry.gd
