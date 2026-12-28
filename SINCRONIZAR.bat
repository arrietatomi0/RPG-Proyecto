@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"

echo ============================================================
echo   Sincronizar RPG con Roblox Studio (y GitHub)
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
  pause
  exit /b 1
)

%PY% "%~dp0tools\studio_mcp.py" sync --save
if errorlevel 1 (
  echo.
  echo [ATENCION] La sincronizacion no termino bien.
  echo Lee el mensaje de arriba ^(CONFLICTO, FRENADO o un Play test corriendo en Studio^).
  echo Si hay un Play / Team Test abierto en Roblox Studio, paramelo y volve a ejecutar este .bat.
  echo.
  pause
  exit /b 1
)

echo.
echo --- Subiendo cambios a GitHub (opcional) ---
set "GIT="
where git >nul 2>nul
if not errorlevel 1 set "GIT=git"
if not defined GIT (
  if exist "C:\Program Files\Git\cmd\git.exe" set "GIT=C:\Program Files\Git\cmd\git.exe"
)
if not defined GIT (
  echo [AVISO] No se encontro Git en esta PC. La sincronizacion con Studio ya quedo hecha.
  echo.
  pause
  exit /b 0
)

if not exist ".git" (
  echo [AVISO] Esta carpeta no es un repositorio Git; solo se sincronizo con Studio.
  echo.
  pause
  exit /b 0
)

set "MSG=%~1"
if "%MSG%"=="" set "MSG=sync automatico"

"%GIT%" add -A
"%GIT%" diff --cached --quiet
if errorlevel 1 (
  "%GIT%" commit -m "%MSG%" >nul
  if errorlevel 1 (
    echo [AVISO] No se pudo crear el commit en Git.
    echo.
    pause
    exit /b 0
  )
  "%GIT%" push origin main
  if errorlevel 1 (
    echo.
    echo [AVISO] Se hizo el commit local, pero no se pudo subir a GitHub.
    echo Puede que el otro colaborador haya subido cambios o que falte iniciar sesion en Git.
    echo Avisale a OpenCode; la sincronizacion con Studio ya quedo hecha.
  ) else (
    echo GitHub actualizado.
  )
) else (
  echo No hay cambios nuevos para GitHub.
)

echo.
echo LISTO. Sincronizacion terminada.
pause
endlocal
