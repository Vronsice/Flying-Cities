@echo off
chcp 1251 >nul
setlocal EnableExtensions
title Автонастройка - Летающие Города

echo.
echo ===  Автонастройка сборки под твой компьютер  ===
echo.
echo Ничего вводить не нужно. Закрой лаунчер и игру, если открыты.
echo.

set "PS1=%TEMP%\fc_tune.ps1"
curl -s -f -m 25 -o "%PS1%" "http://192.168.0.234:8180/tune.ps1"
if not errorlevel 1 goto run
curl -s -f -m 25 -o "%PS1%" "https://markichpc.tail95362d.ts.net/tune.ps1"
if not errorlevel 1 goto run
echo НЕ ВЫШЛО: ноутбук хоста не отвечает.
echo Он должен быть включён, и на нём запущен ярлык
echo «Запуск сервера и обновлений».
goto end

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%"

:end
echo.
pause
