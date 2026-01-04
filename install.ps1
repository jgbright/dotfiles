<#
.SYNOPSIS
    First-time dotfiles setup.

.DESCRIPTION
    Creates bare repo at ~/.dotfiles, checks out files, installs gitdf command.
    For updates after install, use: gitdf update

.PARAMETER RepoUrl
    Your dotfiles repository URL.

.EXAMPLE
    # One-liner install:
    & ([scriptblock]::Create((irm https://raw.githubusercontent.com/YOU/dotfiles/main/install.ps1))) -RepoUrl https://github.com/YOU/dotfiles
#>

param(
    [Parameter(Mandatory = $false)]
    [string]$RepoUrl
)

$BareDir = Join-Path $HOME ".dotfiles"
$BackupBase = Join-Path $HOME ".dotfiles-backup"

function Write-Status {
    param([string]$Msg, [string]$Type = "Info")
    $colors = @{ Success = "Green"; Warning = "Yellow"; Error = "Red"; Info = "Cyan" }
    Write-Host "[$Type] $Msg" -ForegroundColor $colors[$Type]
}

function Invoke-DotGit {
    param([Parameter(ValueFromRemainingArguments)]$Args)
    & git --git-dir="$BareDir" --work-tree="$HOME" @Args
}

function Get-ConflictingFiles {
    param([string]$Output)
    $conflicts = @()
    foreach ($line in ($Output -split "`n")) {
        if ($line -match '^\s+(\S.+)$' -and $line -notmatch 'error:|Please|Aborting|already exists') {
            $file = $Matches[1].Trim()
            if (Test-Path (Join-Path $HOME $file)) { $conflicts += $file }
        }
    }
    return $conflicts
}

function Backup-Files {
    param([string[]]$Files)
    if ($Files.Count -eq 0) { return }
    $timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
    $backupDir = Join-Path $BackupBase $timestamp
    Write-Status "Backing up $($Files.Count) file(s) to $backupDir" "Warning"
    foreach ($file in $Files) {
        $src = Join-Path $HOME $file
        if (Test-Path $src) {
            $dst = Join-Path $backupDir $file
            $null = New-Item -ItemType Directory -Path (Split-Path $dst -Parent) -Force
            Move-Item $src $dst -Force
            Write-Host "  $file"
        }
    }
}

function Install-ProfileSnippet {
    $profileDir = Split-Path $PROFILE -Parent
    if (-not (Test-Path $profileDir)) { $null = New-Item -ItemType Directory -Path $profileDir -Force }
    if (-not (Test-Path $PROFILE)) { $null = New-Item -ItemType File -Path $PROFILE -Force }

    $content = Get-Content $PROFILE -Raw -ErrorAction SilentlyContinue
    if (-not $content) { $content = "" }

    # Remove old snippet
    if ($content -match "# >>> dotfiles >>>") {
        $content = ($content -replace "(?s)# >>> dotfiles >>>.*?# <<< dotfiles <<<", "").Trim()
    }

    # Get snippet from checked-out file or use fallback
    $snippetPath = Join-Path $HOME "scripts/dot-profile.ps1"
    if (Test-Path $snippetPath) {
        $snippet = (Get-Content $snippetPath -Raw) -replace '\{\{DOTFILES_BARE_DIR\}\}', $BareDir
    } else {
        $snippet = @"
# >>> dotfiles >>>
function Invoke-DotfilesGit {
    param([Parameter(Position=0)][string]`$Cmd, [Parameter(ValueFromRemainingArguments)][string[]]`$Args)
    & git --git-dir="$BareDir" --work-tree="`$HOME" `$Cmd @Args
}
Set-Alias -Name gitdf -Value Invoke-DotfilesGit
# <<< dotfiles <<<
"@
    }

    $content = if ($content) { $content.TrimEnd() + "`n`n" + $snippet } else { $snippet }
    Set-Content -Path $PROFILE -Value $content -NoNewline
    Write-Status "Installed gitdf to: $PROFILE" "Success"
}

# =============================================================================
# Main
# =============================================================================

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Status "Git not found" "Error"
    exit 1
}

Write-Host ""
Write-Host "=== Dotfiles Setup ===" -ForegroundColor Cyan
Write-Host ""

# Already installed?
if (Test-Path $BareDir) {
    Write-Status "Already installed. Use 'gitdf pull' to update." "Warning"
    exit 0
}

# Get URL from parameter or local repo
if (-not $RepoUrl -and $PSScriptRoot) {
    Push-Location $PSScriptRoot
    $RepoUrl = git remote get-url origin 2>$null
    Pop-Location
}

if (-not $RepoUrl) {
    Write-Host "Usage:" -ForegroundColor Yellow
    Write-Host '  & ([scriptblock]::Create((irm <raw-url>))) -RepoUrl <repo-url>'
    Write-Host ""
    Write-Host "Example:" -ForegroundColor Yellow
    Write-Host '  & ([scriptblock]::Create((irm https://raw.githubusercontent.com/YOU/dotfiles/main/install.ps1))) -RepoUrl https://github.com/YOU/dotfiles'
    exit 1
}

# Clone bare repo
Write-Status "Cloning: $RepoUrl"
git clone --bare $RepoUrl $BareDir
if ($LASTEXITCODE -ne 0) {
    Write-Status "Clone failed" "Error"
    exit 1
}

Invoke-DotGit config --local status.showUntrackedFiles no

# Checkout with conflict handling
Write-Status "Checking out files..."
$output = (Invoke-DotGit checkout 2>&1) -join "`n"

if ($LASTEXITCODE -ne 0) {
    $conflicts = Get-ConflictingFiles $output
    if ($conflicts.Count -gt 0) {
        Backup-Files $conflicts
        Invoke-DotGit checkout 2>&1 | Out-Null
    }
}

if ($LASTEXITCODE -eq 0) {
    Write-Status "Checkout complete" "Success"
} else {
    Write-Status "Checkout had issues - check manually" "Warning"
}

# Install profile
Install-ProfileSnippet

Write-Host ""
Write-Host "=== Done ===" -ForegroundColor Green
Write-Host ""
Write-Host "Restart your shell, then:"
Write-Host "  gitdf status"
Write-Host "  gitdf pull"
Write-Host "  gitdf help"
Write-Host ""
