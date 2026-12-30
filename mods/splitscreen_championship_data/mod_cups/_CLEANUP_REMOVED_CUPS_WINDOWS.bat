@echo off
setlocal EnableExtensions DisableDelayedExpansion

set "SCRIPT_DIR=%~dp0"
set "INDEX_FILE=%SCRIPT_DIR%_DELETED_FILES.txt"

echo ============================================================
echo  RVGL Split-Screen Championship - Cleanup Removed Cups
echo ============================================================
echo.

if not exist "%INDEX_FILE%" (
    echo No _DELETED_FILES.txt found in:
    echo   %SCRIPT_DIR%
    echo Nothing to clean up.
    echo.
    pause
    exit /b 0
)

set /a REMOVED=0
set /a MISSING=0

for /f "usebackq delims=" %%L in ("%INDEX_FILE%") do (
    call :ProcessLine "%%L"
)

del /f /q "%INDEX_FILE%" >nul 2>&1
if exist "%INDEX_FILE%" (
    echo [WARN] Could not remove _DELETED_FILES.txt
) else (
    echo [OK] Removed _DELETED_FILES.txt
)

echo.
echo Cleanup complete: %REMOVED% file(s) deleted, %MISSING% already removed.
echo.
pause
exit /b 0

:ProcessLine
set "LINE=%~1"
rem Trim leading spaces
for /f "tokens=* delims= " %%A in ("%LINE%") do set "LINE=%%A"
if "%LINE%"=="" goto :eof
if "%LINE:~0,1%"==";" goto :eof
if "%LINE:~0,1%"=="#" goto :eof

rem Safety: only allow single-segment .txt / .modcup filenames inside this folder
echo(%LINE%| findstr /r "[\\/]" >nul && goto :eof
echo(%LINE%| findstr /c:".." >nul && goto :eof
if /i "%LINE%"=="_DELETED_FILES.txt" goto :eof

set "EXT_OK=0"
if /i "%LINE:~-4%"==".txt" set "EXT_OK=1"
if /i "%LINE:~-7%"==".modcup" set "EXT_OK=1"
if "%EXT_OK%"=="0" goto :eof

set "TARGET=%SCRIPT_DIR%%LINE%"
if exist "%TARGET%" (
    del /f /q "%TARGET%" >nul 2>&1
    if exist "%TARGET%" (
        echo [WARN] Failed to delete: %LINE%
    ) else (
        echo [DEL]  %LINE%
        set /a REMOVED+=1
    )
) else (
    set /a MISSING+=1
)
goto :eof
