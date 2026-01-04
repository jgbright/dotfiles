@echo off
REM =============================================================================
REM Dotfiles Sandbox Bootstrap - Layer 1
REM =============================================================================
REM Minimal CMD wrapper for Windows Sandbox LogonCommand.
REM CMD is used because it executes reliably regardless of PowerShell execution
REM policy, which may be restricted in a fresh sandbox environment.
REM
REM This script also handles Git installation before PowerShell runs, since
REM winget is not reliably available in Windows Sandbox.
REM =============================================================================

REM Brief delay to let sandbox desktop fully initialize
REM (LogonCommand can fire before shell is ready)
timeout /t 5 /nobreak > nul

REM Store parameters passed from .wsb LogonCommand
set SANDBOX_MODE=%~1
set SANDBOX_KEEP_OPEN=%~2

REM -----------------------------------------------------------------------------
REM Install Git (required by install.ps1)
REM -----------------------------------------------------------------------------
echo [Bootstrap] Installing Git for Windows...

REM Create temp directory for installer
set GIT_INSTALLER=%TEMP%\git-installer.exe
set GIT_VERSION=2.47.1
set GIT_URL=https://github.com/git-for-windows/git/releases/download/v%GIT_VERSION%.windows.1/Git-%GIT_VERSION%-64-bit.exe

REM Download Git installer using curl (available in Windows 10/11)
echo [Bootstrap] Downloading Git %GIT_VERSION% (this may take a minute)...
curl -L -o "%GIT_INSTALLER%" "%GIT_URL%" 2>nul
if %ERRORLEVEL% neq 0 (
    echo [Bootstrap] ERROR: Failed to download Git installer
    pause
    exit /b 1
)
echo [Bootstrap] Download complete

REM Install Git to user directory (no elevation required)
set GIT_INSTALL_DIR=%LOCALAPPDATA%\Programs\Git
echo [Bootstrap] Running Git installer (user-level install to %GIT_INSTALL_DIR%)...
"%GIT_INSTALLER%" /VERYSILENT /NORESTART /NOCANCEL /SP- /CLOSEAPPLICATIONS /RESTARTAPPLICATIONS /COMPONENTS="icons,ext\reg\shellhere,assoc,assoc_sh" /DIR="%GIT_INSTALL_DIR%"
if %ERRORLEVEL% neq 0 (
    echo [Bootstrap] ERROR: Git installation failed
    pause
    exit /b 1
)

REM Refresh PATH to include Git (installed to user directory)
set "PATH=%PATH%;%GIT_INSTALL_DIR%\cmd;%GIT_INSTALL_DIR%\bin"

REM Verify Git is available
git --version
if %ERRORLEVEL% neq 0 (
    echo [Bootstrap] ERROR: Git not found after installation
    pause
    exit /b 1
)
echo [Bootstrap] Git installed successfully

REM -----------------------------------------------------------------------------
REM Launch PowerShell bootstrap (regular user context)
REM -----------------------------------------------------------------------------
REM Git installed to user directory above, so no elevation needed from here forward

echo [Bootstrap] Launching dotfiles installation...
powershell.exe -ExecutionPolicy Bypass -NoProfile -File "C:\dotfiles-source\sandbox\bootstrap\bootstrap.ps1"

REM Capture exit code from PowerShell
set EXIT_CODE=%ERRORLEVEL%

REM If KeepOpen is set or there was an error, pause before closing
if "%SANDBOX_KEEP_OPEN%"=="1" (
    echo.
    echo ========================================
    echo  Sandbox kept open for inspection.
    echo  Close this window to exit sandbox.
    echo ========================================
    pause
)

exit /b %EXIT_CODE%
