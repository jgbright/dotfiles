# >>> dotfiles >>>
# Dotfiles management - bare repo pattern
# https://www.atlassian.com/git/tutorials/dotfiles

function Invoke-DotfilesGit {
    <#
    .SYNOPSIS
        Git wrapper for dotfiles bare repository.
    .DESCRIPTION
        Passes commands to git with --git-dir and --work-tree set.
        Also provides convenience commands: update, gui, help.
    .EXAMPLE
        gitdf status
        gitdf add .gitconfig
        gitdf update
    #>
    param(
        [Parameter(Position = 0)]
        [string]$Command,

        [Parameter(ValueFromRemainingArguments)]
        [string[]]$Arguments
    )

    $bareDir = "{{DOTFILES_BARE_DIR}}"

    switch ($Command) {
        "gui" {
            $worktreeDir = Join-Path $HOME ".dotfiles-worktree"
            if (Test-Path $worktreeDir) {
                Write-Host "Worktree exists at: $worktreeDir" -ForegroundColor Yellow
                Write-Host "Open this folder in your Git GUI." -ForegroundColor Cyan
            } else {
                Write-Host "Creating worktree..." -ForegroundColor Cyan
                & git --git-dir="$bareDir" worktree add --detach $worktreeDir HEAD
                Write-Host "Created: $worktreeDir" -ForegroundColor Green
            }
            return
        }
        "gui-remove" {
            $worktreeDir = Join-Path $HOME ".dotfiles-worktree"
            if (Test-Path $worktreeDir) {
                & git --git-dir="$bareDir" worktree remove $worktreeDir --force
                Write-Host "Worktree removed." -ForegroundColor Green
            } else {
                Write-Host "No worktree found." -ForegroundColor Yellow
            }
            return
        }
        "help" {
            Write-Host "gitdf - Dotfiles management" -ForegroundColor Cyan
            Write-Host ""
            Write-Host "Usage: gitdf <command> [args]"
            Write-Host ""
            Write-Host "Commands:"
            Write-Host "  gui          Create worktree for Git GUI usage"
            Write-Host "  gui-remove   Remove the GUI worktree"
            Write-Host "  help         Show this help"
            Write-Host "  <git cmd>    Any git command (status, add, commit, push, pull, etc.)"
            Write-Host ""
            Write-Host "Examples:"
            Write-Host "  gitdf status"
            Write-Host "  gitdf pull"
            Write-Host "  gitdf add .gitconfig"
            Write-Host "  gitdf commit -m 'message'"
            return
        }
    }

    # Pass through to git
    $gitArgs = @("--git-dir=$bareDir", "--work-tree=$HOME")
    if ($Command) { $gitArgs += $Command }
    if ($Arguments) { $gitArgs += $Arguments }

    & git @gitArgs
}

Set-Alias -Name gitdf -Value Invoke-DotfilesGit
# <<< dotfiles <<<
