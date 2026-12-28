@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo === flutter upgrade ===
call flutter upgrade
if errorlevel 1 (
  echo.
  echo flutter upgrade failed.
  pause
  exit /b 1
)
echo.
call flutter --version
echo.
call "%~dp0run_project.bat"
