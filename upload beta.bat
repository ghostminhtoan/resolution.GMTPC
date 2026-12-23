@echo off
setlocal EnableExtensions
title Upload Beta Flutter (Edge S3 Speed Trace)

set "EXE_PATH=publish\Resolution-GMTPC.exe"
if not exist "%EXE_PATH%" (
    echo [INFO] %EXE_PATH% not found, running build.bat first...
    call build.bat
    if errorlevel 1 exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\upload_beta_s3.ps1" -FilePath "%EXE_PATH%" -Owner "ghostminhtoan" -Repo "resolution.GMTPC" -Tag "beta-flutter" -ReleaseName "beta flutter" -AssetName "Resolution-GMTPC.exe"
exit /b %ERRORLEVEL%
