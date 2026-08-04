@echo off
chcp 1251 >nul
setlocal EnableExtensions EnableDelayedExpansion

rem ============================================================
rem  Возврат карты и дальнего обзора после переезда сервера
rem
rem  04.08.2026 сервер сменил адрес. Xaero хранит разведанную карту в
rem  папке, названной по IP сервера, поэтому со сменой адреса карта
rem  началась с чистого листа. Старое никуда не делось - лежит в папках
rem  прежних адресов.
rem
rem  Скрипт сводит их все в папку нового адреса. Ничего не удаляет и не
rem  затирает свежее: /XO пропускает файлы старше тех, что уже есть.
rem  Запускать один раз, при закрытой игре.
rem ============================================================

set "MC=%~dp0"
if not exist "%MC%xaero" set "MC=%~dp0minecraft\"
if not exist "%MC%xaero" (
  echo Не нашёл папку xaero.
  echo Положи этот файл туда же, где лежит update.bat, и запусти оттуда.
  pause & exit /b 1
)

set "NEW=Multiplayer_45.138.173.226"
set /a MOVED=0

for %%K in (world-map minimap) do (
  if exist "%MC%xaero\%%K" (
    echo.
    echo === %%K ===
    if not exist "%MC%xaero\%%K\%NEW%" mkdir "%MC%xaero\%%K\%NEW%"
    for /d %%D in ("%MC%xaero\%%K\Multiplayer_*") do (
      if /i not "%%~nxD"=="%NEW%" (
        echo   переношу из %%~nxD
        robocopy "%%D" "%MC%xaero\%%K\%NEW%" /E /XO /NJH /NJS /NDL /NP /NFL >nul
        set /a MOVED+=1
      )
    )
  )
)

echo.
echo Готово, папок обработано: %MOVED%
echo Запускай игру - карта и путевые точки на месте.
echo.
pause
