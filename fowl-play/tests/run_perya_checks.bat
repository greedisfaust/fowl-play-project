@echo off
setlocal EnableExtensions
title Fowl Play - Perya Checks

echo ==========================================
echo   FOWL PLAY - PERYA CHECKS
echo ==========================================
echo.

set "PROJECT=%~dp0.."
set "GODOT=%FOWL_PLAY_GODOT%"
if defined GODOT goto check_godot

for /f "tokens=2,*" %%A in ('reg query "HKCU\Software\Valve\Steam" /v SteamPath 2^>nul ^| findstr /i "SteamPath"') do set "STEAM_PATH=%%B"
if defined STEAM_PATH (
    set "GODOT=%STEAM_PATH%\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
    if exist "%GODOT%" goto check_godot
    set "GODOT=%STEAM_PATH%\steamapps\common\Godot Engine\godot.windows.opt.tools.64.console.exe"
    if exist "%GODOT%" goto check_godot
)

set "GODOT=%ProgramFiles(x86)%\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
if exist "%GODOT%" goto check_godot
set "GODOT=%ProgramFiles(x86)%\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.console.exe"
if exist "%GODOT%" goto check_godot

echo Could not automatically locate your Steam copy of Godot.
set /p "GODOT=Paste the full path to your Godot executable: "
if not defined GODOT goto failed

:check_godot
if not exist "%GODOT%" goto invalid_godot

echo Using Godot: "%GODOT%"
echo Project: "%PROJECT%"
echo.

echo [1/3] Importing project resources...
"%GODOT%" --headless --editor --path "%PROJECT%" --import
if errorlevel 1 goto failed

echo.
echo [2/3] Running Perya rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/perya_rules_test.gd
if errorlevel 1 goto failed

echo.
echo [3/3] Running Perya table scene checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/perya_table_scene_test.gd
if errorlevel 1 goto failed

echo.
echo [4/4] Running physical dice and tray-settlement checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/perya_physics_test.gd
if errorlevel 1 goto failed

echo.
echo ==========================================
echo   PERYA CHECKS PASSED
echo ==========================================
pause
exit /b 0

:invalid_godot
echo ERROR: Godot executable not found: "%GODOT%"
:failed
echo.
echo ==========================================
echo   PERYA CHECKS FAILED
echo ==========================================
pause
exit /b 1
