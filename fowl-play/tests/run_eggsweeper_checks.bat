@echo off
setlocal EnableExtensions
title Fowl Play - Eggsweeper Checks

echo ==========================================
echo   FOWL PLAY - EGGSWEEPER CHECKS
echo ==========================================
echo.

set "PROJECT=%~dp0.."
set "GODOT=%FOWL_PLAY_GODOT%"
if not defined GODOT (
    echo Set FOWL_PLAY_GODOT to your Godot executable before running this check.
    goto failed
)
if not exist "%GODOT%" (
    echo ERROR: Godot executable not found: "%GODOT%"
    goto failed
)

echo Using Godot: "%GODOT%"
echo Project: "%PROJECT%"
echo.

echo [1/3] Importing project resources...
"%GODOT%" --headless --editor --path "%PROJECT%" --import
if errorlevel 1 goto failed

echo.
echo [2/3] Running Eggsweeper rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/eggsweeper_rules_test.gd
if errorlevel 1 goto failed

echo.
echo [3/3] Running Eggsweeper table scene checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/eggsweeper_table_scene_test.gd
if errorlevel 1 goto failed

echo.
echo ==========================================
echo   EGGSWEEPER CHECKS PASSED
echo ==========================================
pause
exit /b 0

:failed
echo.
echo ==========================================
echo   EGGSWEEPER CHECKS FAILED
echo ==========================================
pause
exit /b 1
