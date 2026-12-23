@echo off
setlocal EnableExtensions
title Build Resolution - GMTPC (Single Standalone EXE)

echo [1/4] Building Rust core (release)...
cargo build --manifest-path "rust_core\Cargo.toml" --release
if errorlevel 1 (
    echo [ERROR] Rust build failed!
    exit /b 1
)

echo [2/4] Analyzing Flutter project...
call flutter analyze
if errorlevel 1 (
    echo [ERROR] Flutter analyze failed!
    exit /b 1
)

echo [3/4] Building Flutter Windows (release)...
call flutter build windows --release
if errorlevel 1 (
    echo [ERROR] Flutter build failed!
    exit /b 1
)

copy /Y "rust_core\target\release\rust_core.dll" "build\windows\x64\runner\Release\rust_core.dll" >nul

echo [4/4] Packaging single standalone EXE into publish\Resolution-GMTPC.exe...
if not exist "publish" mkdir "publish"
powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\make_sfx.ps1" -SourceDir "build\windows\x64\runner\Release" -OutputExe "publish\Resolution-GMTPC.exe"
if errorlevel 1 (
    echo [ERROR] Standalone packaging failed!
    exit /b 1
)

echo.
echo [DONE] Standalone EXE ready at: publish\Resolution-GMTPC.exe
exit /b 0
