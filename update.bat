@echo off
chcp 1251 >nul
setlocal EnableExtensions

set "MCDIR=%INST_MC_DIR%"
if not defined MCDIR set "MCDIR=%CD%"
set "MCDIR=%MCDIR:/=\%"

rem --- свежая логика обновления, доставленная packwiz ---
if not exist "%MCDIR%\updater\run.bat" goto builtin
copy /y "%MCDIR%\updater\run.bat" "%MCDIR%\updater\current.bat" >nul
if errorlevel 1 goto builtin
call "%MCDIR%\updater\current.bat"
exit /b %errorlevel%
:builtin


rem корень лаунчера: <корень>\instances\<имя>\minecraft -> на три уровня вверх.
rem Через pushd, а не подстановкой: в имени инстанса бывают скобки.
pushd "%MCDIR%\..\..\.."
set "ROOT=%CD%"
popd

set "JAVA="
set "IJ=%INST_JAVA%"
if defined IJ set "IJ=%IJ:/=\%"
if defined IJ call :pick "%IJ%"
if defined JAVA goto run

for /f "delims=" %%F in ('dir /b /s "%ROOT%\java\java.exe" 2^>nul') do call :pick "%%F"
if defined JAVA goto run

for /f "delims=" %%F in ('where java.exe 2^>nul') do call :pick "%%F"
if defined JAVA goto run

echo [ОБНОВЛЕНИЕ] Java не нашлась - проверить обновления не получилось.
goto fallback

:pick
if defined JAVA exit /b
set "C=%~1"
if /i "%~nx1"=="javaw.exe" if exist "%~dp1java.exe" set "C=%~dp1java.exe"
rem Отсеиваем каталоги: в INST_JAVA у сестры лежала папка, а «if exist» про
rem каталог отвечает «да». Проверяем через «путь\*»: вариант «путь\» врёт —
rem он считает каталогом и обычный файл (проверено на этой машине).
if exist "%C%\*" exit /b
if not exist "%C%" exit /b
set "JAVA=%C%"
exit /b

:run
rem Адреса сервера обновлений проверяем ДО запуска установщика. Иначе packwiz
rem показывает своё англоязычное окно «Failed to download pack.toml ... Quit /
rem Continue without updating» и ждёт клика — брат такое поймал 25.07.2026,
rem когда отвалился туннель.
set "PACKURL="
call :probe "http://192.168.0.234:8180/pack.toml"
call :probe "https://markichpc.tail95362d.ts.net/pack.toml"
if not defined PACKURL goto nohost

"%JAVA%" -jar "%MCDIR%\packwiz-installer-bootstrap.jar" --bootstrap-no-update --bootstrap-main-jar "%MCDIR%\packwiz-installer.jar" "%PACKURL%"
if not errorlevel 1 exit /b 0
goto fallback

:probe
if defined PACKURL exit /b
if not exist "%SystemRoot%\System32\curl.exe" goto probe_blind
curl -s -f -m 6 -o nul "%~1"
if errorlevel 1 exit /b
set "PACKURL=%~1"
echo [ОБНОВЛЕНИЕ] Сервер обновлений: %~1
exit /b
:probe_blind
rem curl входит в Windows с версии 10 1803. Если его нет - проверить нечем,
rem берём первый адрес и пусть установщик разбирается сам.
set "PACKURL=%~1"
exit /b

:nohost
echo [ОБНОВЛЕНИЕ] Ноутбук хоста не отвечает - ни по домашней сети, ни через интернет.

:fallback
dir /b "%MCDIR%\mods\*.jar" >nul 2>&1
if not errorlevel 1 goto asis
echo.
echo [ОБНОВЛЕНИЕ] Скачать сборку не вышло, а модов ещё нет - играть пока нечем.
echo Попроси хоста включить ноут и запустить ярлык «Запуск сервера и обновлений».
exit /b 1

:asis
echo [ОБНОВЛЕНИЕ] Обновиться не вышло - запускаю на текущей версии.
exit /b 0
