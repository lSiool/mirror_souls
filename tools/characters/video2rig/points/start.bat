@echo off
chcp 65001 >nul
title Редактор точек video2rig
rem Папка ИИ — из tools/paths.py (или MS_AI_ROOT)
for /f "usebackq delims=" %%a in (`python -c "import sys; sys.path.insert(0, sys.argv[1]); import paths; print(paths.AI)" "%~dp0..\..\.."`) do set "AI=%%a"
"%AI%\video2rig\.venv\Scripts\python.exe" "%~dp0server.py" %*
if errorlevel 1 pause
