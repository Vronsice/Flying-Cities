@echo off
chcp 1251 >nul
setlocal EnableExtensions
title Характеристики ПК - Летающие Города

echo.
echo ===  Сбор характеристик компьютера  ===
echo.
echo Ничего вводить не нужно. Отчёт сам уйдёт на ноутбук хоста
echo и заодно сохранится на рабочем столе.
echo.

set "PS1=%TEMP%\fc_specs.ps1"
curl -s -f -m 25 -o "%PS1%" "http://192.168.0.234:8180/specs.ps1"
if not errorlevel 1 goto run
curl -s -f -m 25 -o "%PS1%" "https://markichpc.tail95362d.ts.net/specs.ps1"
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
