@echo off
cd /d "%~dp0"
set /p VER="Vvedite versiyu dlya zapiska na itch.io (Enter = 1.2.0): "
if "%VER%"=="" set VER=1.2.0
powershell -ExecutionPolicy Bypass -File "%~dp0publish_to_itch.ps1" -Version "%VER%"
