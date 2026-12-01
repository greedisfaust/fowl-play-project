@echo off
setlocal EnableExtensions
title Fowl Play - Day-End Report Checks
set "PROJECT=%~dp0.."
set "GODOT=%FOWL_PLAY_GODOT%"
if not defined GODOT (
  for /f "tokens=2,*" %%A in ('reg query "HKCU\Software\Valve\Steam" /v SteamPath 2^>nul ^| findstr /i "SteamPath"') do set "STEAM_PATH=%%B"
  if defined STEAM_PATH set "GODOT=%STEAM_PATH%\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
)
if not exist "%GODOT%" (
  set /p "GODOT=Godot executable path: "
)
if not exist "%GODOT%" (
  echo ERROR: Godot executable not found.
  exit /b 1
)
"%GODOT%" --headless --editor --path "%PROJECT%" --import
if errorlevel 1 exit /b 1
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/day_end_report_test.gd
if errorlevel 1 exit /b 1
echo DAY-END REPORT CHECKS PASSED
pause
