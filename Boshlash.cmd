@echo off
rem Avto Tergovchi: o'yinni ishga tushirish (Avtodromdagi Godot 4.7.2 bilan).
rem   Boshlash.cmd            - menyu
rem   Boshlash.cmd patrol     - to'g'ri patrulga
set GODOT=%USERPROFILE%\Desktop\avtodrom\tools\godot\Godot_v4.7.2-stable_win64.exe
if not exist "%GODOT%" (
  echo Godot topilmadi: %GODOT%
  pause
  exit /b 1
)
if "%1"=="patrol" (
  start "" "%GODOT%" --path "%~dp0game" -- --start=patrol
) else (
  start "" "%GODOT%" --path "%~dp0game"
)
