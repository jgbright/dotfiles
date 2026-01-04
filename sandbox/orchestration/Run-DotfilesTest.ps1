#Requires -Version 5.1
<#
.SYNOPSIS
    Dotfiles Sandbox Orchestration - Layer 3

.DESCRIPTION
    Executes the dotfiles installation test inside the sandbox:
    - Local mode: Clones from mapped source (tests committed local changes)
    - Remote mode: Downloads and runs from GitHub (tests published version)
    - Verifies installation completed successfully
    - Reports results and handles errors
#>

$ErrorActionPreference = "Stop"

# Fixed paths
$SourceDir = "C:\dotfiles-source"
$LogDir = "C:\dotfiles-logs"
$Mode = $env:DOTFILES_SANDBOX_MODE
if (-not $Mode) { $Mode = "Local" }
$KeepOpen = $env:DOTFILES_KEEP_OPEN -eq "1"

function Write-Status {
    param([string]$Msg, [string]$Type = "Info")
    $colors = @{ Success = "Green"; Warning = "Yellow"; Error = "Red"; Info = "Cyan" }
    Write-Host "[$Type] $Msg" -ForegroundColor $colors[$Type]
}

function Test-Installation {
    <#
    .SYNOPSIS
        Verify the dotfiles installation completed successfully.
    #>
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host " Verifying Installation" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    $checks = [ordered]@{}
    $allPassed = $true

    # Check 1: Bare repo exists
    $bareDir = Join-Path $HOME ".dotfiles"
    $checks["Bare repo exists at ~/.dotfiles"] = Test-Path $bareDir
    if (-not $checks["Bare repo exists at ~/.dotfiles"]) { $allPassed = $false }

    # Check 2: Profile was updated with dotfiles snippet
    $profileContent = Get-Content $PROFILE -Raw -ErrorAction SilentlyContinue
    $checks["Profile contains dotfiles snippet"] = $profileContent -match "# >>> dotfiles >>>"
    if (-not $checks["Profile contains dotfiles snippet"]) { $allPassed = $false }

    # Check 3: gitdf function is available (reload profile first)
    try {
        . $PROFILE 2>$null
        $gitdfAvailable = $null -ne (Get-Command Invoke-DotfilesGit -ErrorAction SilentlyContinue)
        $checks["gitdf command available"] = $gitdfAvailable
        if (-not $gitdfAvailable) { $allPassed = $false }
    }
    catch {
        $checks["gitdf command available"] = $false
        $allPassed = $false
    }

    # Check 4: Git config is set correctly
    if (Test-Path $bareDir) {
        $configValue = git --git-dir="$bareDir" config --local status.showUntrackedFiles 2>$null
        $checks["Git config showUntrackedFiles=no"] = $configValue -eq "no"
        if ($configValue -ne "no") { $allPassed = $false }
    }

    # Display results
    foreach ($check in $checks.GetEnumerator()) {
        $status = if ($check.Value) { "PASS"; $color = "Green" } else { "FAIL"; $color = "Red" }
        Write-Host "  [$status] $($check.Key)" -ForegroundColor $color
    }

    # Update summary.json with check results
    $summaryPath = Join-Path $LogDir "summary.json"
    if (Test-Path $summaryPath) {
        $summary = Get-Content $summaryPath -Raw | ConvertFrom-Json
        $summary | Add-Member -NotePropertyName "Checks" -NotePropertyValue $checks -Force
        $summary | ConvertTo-Json -Depth 3 | Set-Content $summaryPath -Encoding UTF8
    }

    return $allPassed
}

function Invoke-LocalModeInstall {
    <#
    .SYNOPSIS
        Run installation using local script content + remote repo URL.
    .DESCRIPTION
        Simulates the real install experience (irm | iex) by:
        1. Reading install.ps1 from the mapped local source (tests your local changes)
        2. Executing it via Invoke-Expression (like iex does)
        3. Cloning from the actual Git remote (so git clone works properly)

        This tests your LOCAL install.ps1 script but clones from the REMOTE repo.
        To test fully local (unpushed) changes, push to a branch first.
    #>
    Write-Status "Testing LOCAL mode - local script, remote clone (simulates irm | iex)"
    Write-Host ""

    $installScript = Join-Path $SourceDir "install.ps1"
    if (-not (Test-Path $installScript)) {
        throw "Install script not found: $installScript"
    }

    # Get the remote URL from the local repo's origin
    $repoUrl = git -C $SourceDir remote get-url origin 2>$null
    if (-not $repoUrl) {
        throw "Could not determine repository URL. Ensure local repo has origin remote."
    }

    Write-Status "Script source: $installScript (local)"
    Write-Status "Clone target:  $repoUrl (remote)"
    Write-Host ""

    # Read local script content and execute as scriptblock with parameters
    # This simulates `irm | iex` but allows passing -RepoUrl
    $scriptContent = Get-Content $installScript -Raw
    $scriptBlock = [scriptblock]::Create($scriptContent)
    & $scriptBlock -RepoUrl $repoUrl

    return $LASTEXITCODE
}

function Invoke-RemoteModeInstall {
    <#
    .SYNOPSIS
        Run installation by downloading from GitHub.
    .DESCRIPTION
        Fetches the install script from the remote repository (GitHub).
        This tests what users will actually get when they install.
    #>
    Write-Status "Testing REMOTE mode - downloading from GitHub"
    Write-Host ""

    # Get the remote URL from the local repo's origin
    $repoUrl = git -C $SourceDir remote get-url origin 2>$null

    if (-not $repoUrl) {
        # Try environment variable fallback
        $repoUrl = $env:DOTFILES_REPO_URL
    }

    if (-not $repoUrl) {
        throw "Could not determine repository URL. Set DOTFILES_REPO_URL or ensure local repo has origin remote."
    }

    Write-Status "Repository: $repoUrl"

    # Convert GitHub URL to raw content URL
    # https://github.com/user/repo -> https://raw.githubusercontent.com/user/repo
    $rawBaseUrl = $repoUrl -replace '\.git$', ''
    $rawBaseUrl = $rawBaseUrl -replace 'github\.com', 'raw.githubusercontent.com'
    $rawInstallUrl = "$rawBaseUrl/main/install.ps1"

    Write-Status "Downloading install script from: $rawInstallUrl"
    Write-Host ""

    # Download and execute the install script
    try {
        $scriptContent = Invoke-RestMethod -Uri $rawInstallUrl -ErrorAction Stop
    }
    catch {
        throw "Failed to download install script: $($_.Exception.Message)"
    }

    # Execute the downloaded script
    $scriptBlock = [scriptblock]::Create($scriptContent)
    & $scriptBlock -RepoUrl $repoUrl

    return $LASTEXITCODE
}

# =============================================================================
# Main
# =============================================================================

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host " Running Installation ($Mode Mode)" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$exitCode = 0
$installSuccess = $false
$verifySuccess = $false

try {
    # Run installation based on mode
    switch ($Mode) {
        "Local" {
            $exitCode = Invoke-LocalModeInstall
        }
        "Remote" {
            $exitCode = Invoke-RemoteModeInstall
        }
        default {
            throw "Unknown mode: $Mode. Expected 'Local' or 'Remote'."
        }
    }

    $installSuccess = ($exitCode -eq 0)

    if ($installSuccess) {
        Write-Status "Installation completed" "Success"
    }
    else {
        Write-Status "Installation returned exit code: $exitCode" "Warning"
    }

    # Run verification checks
    $verifySuccess = Test-Installation

    # Final result
    Write-Host ""
    if ($installSuccess -and $verifySuccess) {
        Write-Host "========================================" -ForegroundColor Green
        Write-Host " TEST PASSED" -ForegroundColor Green
        Write-Host "========================================" -ForegroundColor Green

        if ($KeepOpen) {
            Write-Host ""
            Write-Host "Sandbox kept open for manual inspection (-KeepOpen)." -ForegroundColor Yellow
            Write-Host ""
            Write-Host "Useful commands:" -ForegroundColor Cyan
            Write-Host "  gitdf status             # Check dotfiles status"
            Write-Host "  gitdf log --oneline -5   # Recent commits"
            Write-Host "  cat `$PROFILE            # View profile"
            Write-Host ""
            Write-Host "Press any key to close sandbox..." -ForegroundColor Yellow
            $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        }

        $exitCode = 0
    }
    else {
        Write-Host "========================================" -ForegroundColor Red
        Write-Host " TEST FAILED" -ForegroundColor Red
        Write-Host "========================================" -ForegroundColor Red
        Write-Host ""
        Write-Host "  Install success: $installSuccess" -ForegroundColor $(if ($installSuccess) { "Green" } else { "Red" })
        Write-Host "  Verify success:  $verifySuccess" -ForegroundColor $(if ($verifySuccess) { "Green" } else { "Red" })

        # Keep sandbox open on failure
        Write-Host ""
        Write-Host "Sandbox will remain open for debugging." -ForegroundColor Yellow
        Write-Host "You can run commands manually to investigate." -ForegroundColor Yellow
        Write-Host ""
        Write-Host "Useful commands:" -ForegroundColor Cyan
        Write-Host "  dir `$HOME\.dotfiles     # Check bare repo"
        Write-Host "  cat `$PROFILE            # Check profile"
        Write-Host "  git --version            # Verify git"
        Write-Host ""
        Write-Host "Press any key to close sandbox..." -ForegroundColor Yellow
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        $exitCode = 1
    }
}
catch {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Red
    Write-Host " INSTALLATION ERROR" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host ""
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ""
    Write-Host "Stack Trace:" -ForegroundColor Yellow
    Write-Host $_.ScriptStackTrace -ForegroundColor Yellow

    # Keep sandbox open on error
    Write-Host ""
    Write-Host "Sandbox will remain open for debugging." -ForegroundColor Yellow
    Write-Host "Press any key to close sandbox..." -ForegroundColor Yellow
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    $exitCode = 1
}

exit $exitCode
