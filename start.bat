@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"

if not defined LISTEN_ADDR set "LISTEN_ADDR=:8081"

if exist "pop-density-lab-windows-amd64.exe" (
  echo Запуск pop-density-lab-windows-amd64.exe на http://localhost:8081 ...
  "pop-density-lab-windows-amd64.exe" -open %*
  goto :end
)

if exist "pop-density-lab.exe" (
  echo Запуск pop-density-lab.exe на http://localhost:8081 ...
  "pop-density-lab.exe" -open %*
  goto :end
)

where go >nul 2>&1
if %errorlevel%==0 (
  echo Запуск из исходников через Go на http://localhost:8081 ...
  cd /d "%~dp0backend"
  go run . -open %*
  goto :end
)

echo.
echo [Ошибка] Не найден Go и готовый exe-файл.
echo Скачайте pop-density-lab-windows-amd64.exe со страницы релизов:
echo   https://github.com/linzaiq-afk/pop-density-lab/releases/latest
echo и запустите его двойным щелчком!
echo.
pause
exit /b 1

:end
if %errorlevel% neq 0 pause
