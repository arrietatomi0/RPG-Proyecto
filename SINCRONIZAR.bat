@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"

set "NOPAUSE="
if /I "%~1"=="--no-pause" set "NOPAUSE=1"

echo ============================================================
echo   Sincronizar RPG con Roblox Studio
echo ============================================================
echo.

set "PY="
where py >nul 2>nul
if not errorlevel 1 set "PY=py -3"
if not defined PY (
  where python >nul 2>nul
  if not errorlevel 1 set "PY=python"
)
if not defined PY (
  echo [ERROR] No se encontro Python. Instalalo o agregalo al PATH.
  echo.
  if not defined NOPAUSE pause
  exit /b 1
)

%PY% "%~dp0tools\studio_mcp.py" sync --save
if errorlevel 1 (
  echo.
  echo [ATENCION] La sincronizacion no termino bien.
  echo Lee el mensaje de arriba ^(CONFLICTO, FRENADO o un Play test corriendo en Studio^).
  echo Si hay un Play / Team Test abierto en Roblox Studio, paramelo y volve a ejecutar este .bat.
  echo.
  if not defined NOPAUSE pause
  exit /b 1
)

echo.
echo LISTO. Cambios sincronizados con Roblox Studio y version guardada.
if not defined NOPAUSE pause
endlocal
