:: PATH: deploy_fix.bat
@echo off
SETLOCAL EnableDelayedExpansion

:: CONFIGURACIÓN DE INFRAESTRUCTURA
set REPO_URL=https://github.com/jalfpozuelo-alt/ultreia_ai_web.git
set BUILD_DIR=build\web

echo [1/4] INICIANDO LIMPIEZA Y COMPILACION FLUTTER (MODO COMPATIBILIDAD V2)...
call flutter clean
:: Limpieza de cache de pub para asegurar resolucion limpia de dependencias
call flutter pub cache clean --force
call flutter pub get

:: Compilación rectificada:
:: Se elimina --web-renderer por conflicto de version detectado en el terminal.
:: Se mantiene --no-wasm-dry-run para evitar fallos de pre-procesamiento WASM.
call flutter build web --release --base-href "/ultreia_ai_web/" --no-wasm-dry-run --no-tree-shake-icons

if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] La compilacion de Flutter ha fallado. Abortando.
    echo Verifica la sintaxis de tus archivos Dart y el pubspec.yaml[cite: 2].
    pause
    exit /b %ERRORLEVEL%
)

echo [2/4] PREPARANDO DIRECTORIO DE DESPLIEGUE...
if not exist %BUILD_DIR% (
    echo [ERROR] No se encuentra la carpeta build\web.
    pause
    exit /b 1
)

cd %BUILD_DIR%

:: Limpieza de Git previa (Zero-Trust)
if exist .git (
    echo [INFO] Limpiando configuracion git antigua...
    rd /s /q .git
)

echo [3/4] INICIALIZANDO REPOSITORIO DE HOSTING...
git init
git branch -M main
git add .
git commit -m "INFRA: Clean Sync - Versioning Fixed tras fallo de sintaxis"

echo [4/4] SINCRONIZANDO CON GITHUB PAGES...
git remote add origin %REPO_URL%
git push origin main --force

if %ERRORLEVEL% EQU 0 (
    echo.
    echo [EXITO] Aplicacion desplegada correctamente.
    echo URL: https://jalfpozuelo-alt.github.io/ultreia_ai_web/
    echo.
) else (
    echo [ERROR] Fallo al subir al repositorio. Verifica permisos de Git.
)

cd ..\..
pause