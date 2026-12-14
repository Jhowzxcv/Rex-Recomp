@echo off
rem Rex-Recomp - autor: Jhowzxcv (https://github.com/Jhowzxcv)
rem Instalacao automatica: de dois cliques. Antes, coloque o seu jogo na pasta game\.
rem O passo a passo manual esta em docs\INSTALL.md.
setlocal
title Rex-Recomp - instalacao
if not exist "%~dp0..\.git" (
  echo.
  echo [ERRO] Esta pasta nao veio de um "git clone". O ReXGlue SDK e um submodulo do git
  echo e nao vem no ZIP do GitHub. Baixe o projeto com:
  echo   git clone --recurse-submodules https://github.com/Jhowzxcv/Rex-Recomp
  echo.
  if not defined GENREX_SETUP_NOPAUSE pause
  exit /b 1
)
rem RemoteSigned: roda os scripts do proprio clone (sem marca de download) sem
rem desligar a checagem de assinatura dos scripts baixados da internet.
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0setup.ps1" %*
set "CODE=%ERRORLEVEL%"
if not defined GENREX_SETUP_NOPAUSE pause
exit /b %CODE%