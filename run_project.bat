@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo === Checking Flutter ===
where flutter
if errorlevel 1 (
  echo.
  echo Flutter is not installed or not in PATH.
  pause
  exit /b 1
)
echo.
echo === flutter pub get ===
call flutter pub get
if errorlevel 1 (
  echo.
  echo flutter pub get failed.
  pause
  exit /b 1
)
echo.
echo === flutter run -d chrome ===
call flutter run -d chrome
echo.
pause
