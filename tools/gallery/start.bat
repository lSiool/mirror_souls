@echo off
chcp 65001 >nul
title Модели Осколков
rem Обновить страницу моделей и открыть её в браузере
python -X utf8 "%~dp0update.py" open
if errorlevel 1 pause
