<#
.SYNOPSIS
    Launch dotfiles installation test in Windows Sandbox.

.DESCRIPTION
    Creates an ephemeral Windows Sandbox environment to test the dotfiles
    installation script without affecting the host system. The sandbox starts
    fresh each time, runs the installation, verifies success, and then closes.

    Logs are persisted to the sandbox/logs directory on the host machine for
    review after the sandbox closes.

.PARAMETER Mode
    Test mode:
    - 'Local': Tests your local install.ps1 script (even uncommitted changes),
               but clones from the remote origin. Simulates 'irm | iex' flow.
    - 'Remote': Tests the published version from GitHub. Downloads and runs.
    Default: Local

.PARAMETER KeepOpen
    Keep the sandbox window open after test completion, even on success.
    Useful for manual inspection. (Sandbox always stays open on failure.)

.PARAMETER RepoUrl
    Override the repository URL for Remote mode. If not specified, uses the
    origin remote from the local repository.

.EXAMPLE
    .\sandbox\Test-Dotfiles.ps1
    # Test local install.ps1 script with remote clone (most common usage)

.EXAMPLE
    .\sandbox\Test-Dotfiles.ps1 -Mode Remote
    # Test what users will get from GitHub

.EXAMPLE
    .\sandbox\Test-Dotfiles.ps1 -KeepOpen
    # Test and keep sandbox open for exploration

.EXAMPLE
    .\sandbox\Test-Dotfiles.ps1 -Mode Remote -RepoUrl "https://github.com/user/dotfiles"
    # Test specific remote repository
#>

param(
    [Parameter(Position = 0)]
    [ValidateSet("Local", "Remote")]
    [string]$Mode = "Local",

    [switch]$KeepOpen,

    [string]$RepoUrl
)

$ErrorActionPreference = "Stop"

function Write-Status {
    param([string]$Msg, [string]$Type = "Info")
    $colors = @{ Success = "Green"; Warning = "Yellow"; Error = "Red"; Info = "Cyan" }
    Write-Host "[$Type] $Msg" -ForegroundColor $colors[$Type]
}

function Test-SandboxEnabled {
    <#
    .SYNOPSIS
        Check if Windows Sandbox feature is enabled.
    .NOTES
        Uses non-elevated detection methods:
        1. Check if WindowsSandbox.exe exists in System32
        2. Verify the executable is accessible via Get-Command
    #>

    # Method 1: Check if WindowsSandbox.exe exists in System32
    $sandboxExePath = Join-Path $env:SystemRoot "System32\WindowsSandbox.exe"
    if (Test-Path $sandboxExePath) {
        return $true
    }

    # Method 2: Try Get-Command as fallback (in case it's in PATH but different location)
    $sandboxCommand = Get-Command "WindowsSandbox.exe" -ErrorAction SilentlyContinue
    if ($sandboxCommand) {
        return $true
    }

    return $false
}

function Show-SandboxEnableInstructions {
    Write-Host ""
    Write-Host "Windows Sandbox is not enabled on this system." -ForegroundColor Red
    Write-Host ""
    Write-Host "To enable Windows Sandbox:" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  Option 1: PowerShell (as Administrator)" -ForegroundColor Cyan
    Write-Host '    Enable-WindowsOptionalFeature -Online -FeatureName "Containers-DisposableClientVM" -All -NoRestart'
    Write-Host ""
    Write-Host "  Option 2: Windows Settings" -ForegroundColor Cyan
    Write-Host "    Settings > Apps > Optional features > More Windows features > Windows Sandbox"
    Write-Host ""
    Write-Host "Requirements:" -ForegroundColor Yellow
    Write-Host "  - Windows 10/11 Pro, Enterprise, or Education"
    Write-Host "  - Virtualization enabled in BIOS"
    Write-Host "  - Restart required after enabling"
    Write-Host ""
}

function New-SandboxConfig {
    <#
    .SYNOPSIS
        Generate the .wsb configuration file for Windows Sandbox.
    #>
    param(
        [string]$RepoRoot,
        [string]$LogDir,
        [string]$Mode,
        [bool]$KeepOpen
    )

    $keepOpenFlag = if ($KeepOpen) { "1" } else { "0" }

    # Build the LogonCommand - Launch bootstrap.cmd in a VISIBLE console window
    # Without "start", LogonCommand runs hidden in the background
    # /wait ensures sandbox stays alive until the window closes
    # /k keeps window open after completion for inspection
    $bootstrapCmd = "C:\dotfiles-source\sandbox\bootstrap\bootstrap.cmd $Mode $keepOpenFlag"
    $logonCommand = "cmd.exe /c start /wait cmd.exe /k `"$bootstrapCmd`""

    # XML-escape the logon command (& > < " must be escaped for valid XML)
    $logonCommandXml = $logonCommand -replace '&', '&amp;' -replace '<', '&lt;' -replace '>', '&gt;' -replace '"', '&quot;'

    # Generate WSB XML configuration
    $wsbConfig = @"
<Configuration>
    <VGpu>Disable</VGpu>
    <Networking>Enable</Networking>
    <MappedFolders>
        <MappedFolder>
            <HostFolder>$RepoRoot</HostFolder>
            <SandboxFolder>C:\dotfiles-source</SandboxFolder>
            <ReadOnly>true</ReadOnly>
        </MappedFolder>
        <MappedFolder>
            <HostFolder>$LogDir</HostFolder>
            <SandboxFolder>C:\dotfiles-logs</SandboxFolder>
            <ReadOnly>false</ReadOnly>
        </MappedFolder>
    </MappedFolders>
    <LogonCommand>
        <Command>$logonCommandXml</Command>
    </LogonCommand>
</Configuration>
"@

    return $wsbConfig
}

# =============================================================================
# Main
# =============================================================================

Write-Host ""
Write-Host "=== Dotfiles Sandbox Test ===" -ForegroundColor Cyan
Write-Host ""

# Get repository root (parent of sandbox directory)
$scriptDir = $PSScriptRoot
$repoRoot = Split-Path $scriptDir -Parent

# Verify we're in the right place
if (-not (Test-Path (Join-Path $repoRoot "install.ps1"))) {
    Write-Status "Could not find install.ps1 in repository root: $repoRoot" "Error"
    exit 1
}

# Check prerequisites
Write-Status "Checking prerequisites..."

if (-not (Test-SandboxEnabled)) {
    Show-SandboxEnableInstructions
    exit 1
}
Write-Status "Windows Sandbox is enabled" "Success"

# For Remote mode, verify we can determine the repo URL
if ($Mode -eq "Remote" -and -not $RepoUrl) {
    Push-Location $repoRoot
    $RepoUrl = git remote get-url origin 2>$null
    Pop-Location

    if (-not $RepoUrl) {
        Write-Status "Remote mode requires a repository URL." "Error"
        Write-Host "  Use -RepoUrl parameter or ensure local repo has 'origin' remote." -ForegroundColor Yellow
        exit 1
    }
    Write-Status "Repository URL: $RepoUrl" "Info"
}

# Create timestamped log directory
$timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$logDir = Join-Path $scriptDir "logs\$timestamp"

Write-Status "Creating log directory: $logDir"
$null = New-Item -ItemType Directory -Path $logDir -Force

# Generate sandbox configuration
Write-Status "Generating sandbox configuration..."

$wsbConfig = New-SandboxConfig -RepoRoot $repoRoot -LogDir $logDir -Mode $Mode -KeepOpen $KeepOpen.IsPresent
$wsbPath = Join-Path $logDir "test.wsb"

# Write config with UTF-8 encoding (no BOM)
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($wsbPath, $wsbConfig, $utf8NoBom)

Write-Status "Configuration saved to: $wsbPath" "Info"

# Set environment variable for repo URL (for Remote mode)
if ($RepoUrl) {
    $env:DOTFILES_REPO_URL = $RepoUrl
}

# Launch Windows Sandbox
Write-Status "Launching Windows Sandbox..." "Info"
Write-Host ""

Start-Process -FilePath "WindowsSandbox.exe" -ArgumentList $wsbPath

Write-Host "========================================" -ForegroundColor Green
Write-Host " Sandbox Launched" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host ""
Write-Host "Mode: $Mode" -ForegroundColor Cyan
Write-Host ""
Write-Host "The sandbox window should appear shortly." -ForegroundColor Yellow
Write-Host "Monitor progress in the sandbox console window."
Write-Host ""
Write-Host "Logs:" -ForegroundColor Cyan
Write-Host "  $logDir\transcript.log" -ForegroundColor White
Write-Host "  $logDir\summary.json" -ForegroundColor White
Write-Host ""
