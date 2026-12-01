@echo off
if /i not "%~1"=="__runner" (
	start "Fowl Play Casino Checks" cmd /k ""%~f0" __runner"
	exit /b
)
setlocal
echo Fowl Play casino test runner
echo This window will remain open so you can read the results.
echo.
set "GODOT=%ProgramFiles(x86)%\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
if exist "%GODOT%" goto godot_found
echo Could not find Steam Godot at:
echo %GODOT%
echo.
echo Edit the GODOT path near the top of this file to match your Steam installation.
pause
exit /b 2
:godot_found
set "PROJECT=%~dp0.."
echo Importing Fowl Play project...
"%GODOT%" --headless --editor --path "%PROJECT%" --import
if errorlevel 1 goto failed
echo.
echo Running shared terminal text checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/m3_screen_text_test.gd
if errorlevel 1 goto failed
echo.
echo Running betting terminal display checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/betting_terminal_display_test.gd
if errorlevel 1 goto failed
echo.
echo Running shared wallet checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/casino_wallet_test.gd
if errorlevel 1 goto failed
echo.
echo Running BaseTable checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/base_table_test.gd
if errorlevel 1 goto failed
echo.
echo Running casino manager checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/casino_manager_test.gd
if errorlevel 1 goto failed
echo.
echo Running day-end report checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/day_end_report_test.gd
if errorlevel 1 goto failed
echo.
echo Running casino table spawner checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/casino_table_spawner_test.gd
if errorlevel 1 goto failed
echo.
echo Running Chicken Cross rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/chicken_cross_rules_test.gd
if errorlevel 1 goto failed
echo.
echo Running betting keypad checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/betting_keypad_test.gd
if errorlevel 1 goto failed
echo.
echo Running Chicken Cross table checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/chicken_cross_table_test.gd
if errorlevel 1 goto failed
echo Running Eggsweeper rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/eggsweeper_rules_test.gd
if errorlevel 1 goto failed
echo.
echo Running Eggsweeper table scene checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/eggsweeper_table_scene_test.gd
if errorlevel 1 goto failed
echo.
echo Running Perya rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/perya_rules_test.gd
if errorlevel 1 goto failed
echo.
echo Running Perya table scene checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/perya_table_scene_test.gd
if errorlevel 1 goto failed
echo.
echo Running Egg Plinko rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/egg_plinko_rules_test.gd
if errorlevel 1 goto failed
echo.
echo Running Egg Plinko table checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/egg_plinko_table_test.gd
if errorlevel 1 goto failed
echo.
echo Running Cluckpot table checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/cluckpot_table_test.gd
if errorlevel 1 goto failed
echo.
echo Running Perya physical dice checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/perya_physics_test.gd
if errorlevel 1 goto failed
echo.
echo Running casino ceiling vault checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/casino_ceiling_builder_test.gd
if errorlevel 1 goto failed
echo.
echo Running Wheel of Fortune rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/wheel_of_fortune_rules_test.gd
if errorlevel 1 goto failed
echo.
echo Running Wheel of Fortune table scene checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/wheel_of_fortune_table_test.gd
if errorlevel 1 goto failed
echo.
echo Running European Roulette rules checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/roulette_rules_test.gd
if errorlevel 1 goto failed
echo.
echo Running European Roulette table checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/roulette_table_test.gd
if errorlevel 1 goto failed
echo.
echo Running European Roulette scene checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/roulette_table_scene_test.gd
if errorlevel 1 goto failed
echo.
echo Running European Roulette physical spin checks...
"%GODOT%" --headless --path "%PROJECT%" --script res://tests/roulette_physics_test.gd
if errorlevel 1 goto failed
echo.
echo ALL CASINO CHECKS PASSED
pause
exit /b 0
:failed
echo.
echo CASINO CHECKS FAILED. Review the error output above.
pause
exit /b 1
