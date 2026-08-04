@echo off
chcp 1251 >nul
setlocal EnableExtensions
title Починка обновлений - Летающие Города

echo.
echo ===  Летающие Города: починка обновлений  ===
echo.

set "N=0"
for %%R in ("%APPDATA%\ElyPrismLauncher" "%APPDATA%\PrismLauncher") do call :scan "%%~R"

rem Лаунчер бывает установлен не в стандартную папку (портативная копия, другой
rem диск). Тогда ищем сборку по опознавательному файлу — дольше, зато найдётся.
if not "%N%"=="0" goto done
echo Сборки в обычной папке лаунчера нет - ищу по компьютеру, до минуты...
for %%R in ("%USERPROFILE%") do call :deep "%%~R"

:done
if "%N%"=="0" goto nothing
echo.
echo Готово. Исправлено сборок: %N%
echo Запускай игру - обновление пойдёт само.
goto end

:scan
set "INST=%~1\instances"
if not exist "%INST%\*" exit /b
for /d %%D in ("%INST%\*") do call :fix "%%~fD"
exit /b

:deep
if not exist "%~1\*" exit /b
for /f "delims=" %%F in ('dir /b /s "%~1\packwiz-installer-bootstrap.jar" 2^>nul') do call :fixmc "%%~dpF"
exit /b

:fix
call :fixmc "%~1\minecraft"
exit /b

:fixmc
set "MC=%~1"
if "%MC:~-1%"=="\" set "MC=%MC:~0,-1%"
if not exist "%MC%\packwiz-installer-bootstrap.jar" exit /b
for %%I in ("%MC%\..") do echo Сборка: %%~nxI
curl -s -f -m 20 -o "%MC%\update.bat.new" "http://192.168.0.234:8180/update.bat"
if not errorlevel 1 goto got
curl -s -f -m 20 -o "%MC%\update.bat.new" "https://markichpc.tail95362d.ts.net/update.bat"
if not errorlevel 1 goto got
echo    НЕ ВЫШЛО: ноутбук хоста не отвечает. Он должен быть включён,
echo    и на нём запущен ярлык «Запуск сервера и обновлений».
exit /b

:got
move /y "%MC%\update.bat.new" "%MC%\update.bat" >nul
set /a N+=1
echo    исправлено
exit /b

:nothing
echo Сборка «Летающие Города» не найдена.
echo Проверь, что лаунчер PineconeMC установлен и сборка в нём импортирована.

:end
echo.
pause
