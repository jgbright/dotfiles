#Requires -Version 5.1
<#
.SYNOPSIS
    Dotfiles Sandbox Bootstrap - Layer 2

.DESCRIPTION
    Sets up the sandbox environment for dotfiles testing:
    - Starts transcript logging to persist output after sandbox closes
    - Sets environment variables for sandbox detection
    - Verifies Git is available (installed by bootstrap.cmd)
    - Invokes the test orchestration script
#>

$ErrorActionPreference = "Stop"

# Fixed paths (mapped by .wsb configuration)
$LogDir = "C:\dotfiles-logs"
$SourceDir = "C:\dotfiles-source"
$TranscriptPath = Join-Path $LogDir "transcript.log"

# Read parameters from environment (set by bootstrap.cmd)
$Mode = $env:SANDBOX_MODE
if (-not $Mode) { $Mode = "Local" }
$KeepOpen = $env:SANDBOX_KEEP_OPEN -eq "1"

# Propagate KeepOpen to orchestration script via environment
$env:DOTFILES_KEEP_OPEN = if ($KeepOpen) { "1" } else { "0" }

# Initialize result tracking
$result = @{
    Timestamp     = Get-Date -Format "o"
    Mode          = $Mode
    ExitCode      = 0
    Success       = $false
    GitInstalled  = $false
    Error         = $null
}

function Write-Status {
    param([string]$Msg, [string]$Type = "Info")
    $colors = @{ Success = "Green"; Warning = "Yellow"; Error = "Red"; Info = "Cyan" }
    Write-Host "[$Type] $Msg" -ForegroundColor $colors[$Type]
}

function Test-GitAvailable {
    <#
    .SYNOPSIS
        Verify Git is available (installed by bootstrap.cmd before PowerShell runs).
    #>
    Write-Status "Verifying Git installation..." "Info"

    # Ensure Git paths are in PATH (in case CMD PATH wasn't fully inherited)
    # Git is installed to user directory, not Program Files (no elevation required)
    $gitInstallDir = Join-Path $env:LOCALAPPDATA "Programs\Git"
    $gitPaths = @(
        "$gitInstallDir\cmd"
        "$gitInstallDir\bin"
    )
    foreach ($path in $gitPaths) {
        if ((Test-Path $path) -and ($env:Path -notlike "*$path*")) {
            $env:Path = "$env:Path;$path"
        }
    }

    # Verify Git is available
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    if (-not $gitCmd) {
        throw "Git not found in PATH. Bootstrap.cmd should have installed it."
    }

    Write-Status "Git available: $(git --version)" "Success"
    return $true
}

function Set-GitSafeDirectory {
    <#
    .SYNOPSIS
        Mark the mapped source directory as safe for Git operations.
    .DESCRIPTION
        Windows Sandbox runs as a different user than the host, so Git's
        "dubious ownership" security check fails on mapped folders.
        We explicitly trust the source directory to allow git operations.
    #>
    Write-Status "Configuring Git safe directory for sandbox..." "Info"

    # The mapped source folder needs to be marked safe
    # Use forward slashes for Git config (works on Windows)
    git config --global --add safe.directory "C:/dotfiles-source"

    Write-Status "Git safe.directory configured" "Success"
}

try {
    # Start transcript for full logging
    Start-Transcript -Path $TranscriptPath -Force | Out-Null

    # Set sandbox detection environment variables
    $env:DOTFILES_SANDBOX = "1"
    $env:DOTFILES_SANDBOX_MODE = $Mode

    # Display header
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host " Dotfiles Sandbox Test Environment" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Timestamp:     $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    Write-Host "Mode:          $Mode"
    Write-Host "User:          $env:USERNAME"
    Write-Host "PowerShell:    $($PSVersionTable.PSVersion)"
    Write-Host "Log Directory: $LogDir"
    Write-Host ""

    # Verify Git is available (installed by bootstrap.cmd)
    $result.GitInstalled = Test-GitAvailable

    # Configure Git to trust the mapped source directory
    Set-GitSafeDirectory

    # Invoke the test orchestration script
    Write-Host ""
    $orchestrationScript = Join-Path $SourceDir "sandbox\orchestration\Run-DotfilesTest.ps1"

    if (-not (Test-Path $orchestrationScript)) {
        throw "Orchestration script not found: $orchestrationScript"
    }

    & $orchestrationScript
    $result.ExitCode = $LASTEXITCODE
    $result.Success = ($result.ExitCode -eq 0)
}
catch {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Red
    Write-Host " BOOTSTRAP ERROR" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host ""
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ""
    Write-Host "Stack Trace:" -ForegroundColor Yellow
    Write-Host $_.ScriptStackTrace -ForegroundColor Yellow

    $result.ExitCode = 1
    $result.Success = $false
    $result.Error = $_.Exception.Message

    # On error, always keep sandbox open for debugging
    Write-Host ""
    Write-Host "Sandbox will remain open for debugging." -ForegroundColor Yellow
    Write-Host "Press any key to close..." -ForegroundColor Yellow
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
}
finally {
    # Stop transcript
    Stop-Transcript -ErrorAction SilentlyContinue | Out-Null

    # Write summary JSON
    $summaryPath = Join-Path $LogDir "summary.json"
    $result | ConvertTo-Json -Depth 3 | Set-Content -Path $summaryPath -Encoding UTF8
}

exit $result.ExitCode
