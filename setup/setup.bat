@echo off
rem Rex-Recomp - autor: Jhowzxcv (https://github.com/Jhowzxcv)
rem Instalacao automatica: de dois cliques. Antes, coloque o seu jogo na pasta game\.
rem O passo a passo manual esta em docs\INSTALL.md.
setlocal
title Rex-Recomp - instalacao
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
set "CODE=%ERRORLEVEL%"
if not defined GENREX_SETUP_NOPAUSE pause
exit /b %CODE%