@echo off
chcp 65001 >nul
set "_SCRIPT=%~dp0CorelDRAW-Cleaner.ps1"
powershell.exe -NoProfile -Command "Start-Process -FilePath powershell.exe -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','%_SCRIPT%' -Verb RunAs"
exit /b
