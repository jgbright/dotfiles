# Dotfiles

A lightweight dotfiles management system using Git's bare repository pattern. No frameworks, no symlinks, just Git.

## Features

- **Bare repo pattern**: Your home directory *is* the work tree
- **Cross-platform**: Works on Windows (PowerShell 5.1+) and Linux/macOS (PowerShell 7+)
- **One-line install**: Get up and running on a new machine quickly
- **No symlinks**: Avoids Windows permission issues entirely
- **Conflict-safe**: Backs up existing files before overwriting
- **Git GUI support**: Optional worktree for Fork, GitKraken, etc.

## Quick Start

### Install (New Machine)

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/YOU/dotfiles/main/install.ps1))) -RepoUrl https://github.com/YOU/dotfiles
```

Then restart your shell.

### Update

```powershell
gitdf pull
```

### Verify

```powershell
gitdf status
gitdf help
```

## How It Works

This system uses Git's `--git-dir` and `--work-tree` flags to manage dotfiles directly in your home directory without symlinks.

```
$HOME/                          # Your home directory (work tree)
├── .dotfiles/                  # Bare Git repository (hidden)
├── .gitconfig                  # Tracked dotfile
├── .config/                    # Tracked config directory
│   └── powershell/
│       └── profile.ps1
└── ...
```

The `gitdf` command (alias for `Invoke-DotfilesGit`) wraps Git commands:

```powershell
# These are equivalent:
gitdf status
git --git-dir="$HOME/.dotfiles" --work-tree="$HOME" status
```

### Why Bare Repo?

- **No symlinks**: Files live directly in `$HOME`, not symlinked from elsewhere
- **Native Git**: Use standard Git commands (via `gitdf` wrapper)
- **Simple mental model**: Your home IS the repo's work tree
- **No external tools**: Just Git and PowerShell

## Usage

### Basic Commands

```powershell
gitdf status              # Show status of tracked files
gitdf add .gitconfig      # Stage a file
gitdf commit -m "msg"     # Commit changes
gitdf push                # Push to remote
gitdf pull                # Pull changes
gitdf diff                # Show unstaged changes
gitdf log --oneline       # View history
```

### Adding a New Dotfile

```powershell
# 1. Create or edit the file in your home directory
notepad $HOME/.gitconfig

# 2. Stage it
gitdf add .gitconfig

# 3. Commit
gitdf commit -m "Add gitconfig"

# 4. Push
gitdf push
```

### Adding a Directory

```powershell
# Stage specific files (recommended)
gitdf add .config/powershell/profile.ps1

# Or stage an entire directory
gitdf add .config/powershell/
```

### Checking What's Tracked

```powershell
# List all tracked files
gitdf ls-tree -r HEAD --name-only

# Check if a specific file is tracked
gitdf ls-files .gitconfig
```

### Removing a File from Tracking

```powershell
# Stop tracking but keep the file
gitdf rm --cached .secrets

# Stop tracking and delete the file
gitdf rm .secrets
```

## Per-Machine Branching

Use branches for machine-specific configurations:

```powershell
# Create a branch for your work machine
gitdf checkout -b work/laptop

# Make machine-specific changes
gitdf add .gitconfig
gitdf commit -m "Work-specific git config"
gitdf push -u origin work/laptop

# On another machine, use a different branch
gitdf checkout -b home/desktop
```

**Recommended branch naming:**
- `main` - Common configuration (shared across all machines)
- `windows/desktop` - Windows desktop specific
- `windows/laptop` - Windows laptop specific
- `linux/server` - Linux server specific
- `work/laptop` - Work machine specific

**Workflow:**
1. Keep common settings in `main`
2. Create machine-specific branches from `main`
3. Periodically merge `main` into machine branches to get updates:
   ```powershell
   gitdf checkout work/laptop
   gitdf merge main
   ```

## Git GUI Support

Git GUIs (Fork, GitKraken, Sourcetree, etc.) typically expect a `.git` folder in the working directory. Bare repositories don't work this way, which makes GUI usage awkward.

### Solution: GUI Worktree

The `gitdf gui` command creates a worktree that GUIs can open:

```powershell
# Create the worktree
gitdf gui

# Opens $HOME/.dotfiles-worktree which you can open in Fork, etc.
```

**What this does:**
- Creates a detached worktree at `$HOME/.dotfiles-worktree`
- This folder has a `.git` file pointing to the bare repo
- GUIs can open this folder and show history, diffs, etc.

**Limitations:**
- Changes made in the GUI worktree need to be committed there
- You can't have the same branch checked out in both places
- Use detached HEAD mode (default) or create a separate branch

**Remove the worktree:**
```powershell
gitdf gui-remove
```

### Alternative: GUI Workflow Without Worktree

Some GUIs support opening a repository by specifying the `.git` directory:

1. In Fork: `File > Open Repository` then navigate to `$HOME/.dotfiles`
2. Set the working directory to `$HOME` when prompted

Results vary by GUI. Fork works reasonably well; others may not.

## Conflict Handling

When installing on a machine with existing dotfiles, the installer:

1. Attempts checkout
2. If conflicts exist, backs them up to `$HOME/.dotfiles-backup/<timestamp>/`
3. Retries checkout

**Restoring backups:**
```powershell
# List backups
ls $HOME/.dotfiles-backup/

# Restore a specific file
cp $HOME/.dotfiles-backup/2024-01-15_10-30-00/.gitconfig $HOME/.gitconfig
```

## File Structure

```
dotfiles/                       # This repository
├── README.md                   # This file
├── install.ps1                 # Installer script
├── .gitconfig                  # Example: Git configuration
├── .config/
│   └── powershell/
│       └── profile.ps1         # Example: PowerShell profile
└── ...                         # Your dotfiles

$HOME/                          # After installation
├── .dotfiles/                  # Bare repository
├── .dotfiles-backup/           # Backup folder (if conflicts occurred)
│   └── 2024-01-15_10-30-00/
├── .dotfiles-worktree/         # GUI worktree (optional)
└── (your dotfiles)
```

## Common Tasks

### Fresh Machine Setup

```powershell
# Install
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/YOU/dotfiles/main/install.ps1))) -RepoUrl https://github.com/YOU/dotfiles

# Restart shell, then optionally switch branch
gitdf checkout windows/desktop
```

### Adding New Dotfiles

```powershell
gitdf add .newconfig
gitdf commit -m "Add newconfig"
gitdf push
```

### Updating from Remote

```powershell
gitdf pull
```

### Viewing What Would Be Overwritten

Before pulling changes:
```powershell
gitdf fetch
gitdf diff HEAD..origin/main --name-only
```

### Ignoring Local Changes to a Tracked File

```powershell
# Temporarily ignore changes
gitdf update-index --assume-unchanged .localconfig

# Start tracking changes again
gitdf update-index --no-assume-unchanged .localconfig
```

### Checking Dotfiles on a Machine Without Installing

```powershell
# Clone to a temp folder (doesn't affect home directory)
git clone --bare https://github.com/USER/dotfiles.git ~/temp-dotfiles

# View files
git --git-dir="$HOME/temp-dotfiles" --work-tree="$HOME" ls-tree -r HEAD --name-only

# Clean up
rm -rf ~/temp-dotfiles
```

## Testing / Acceptance Criteria

### Fresh Machine Test

1. On a machine with Git and PowerShell installed
2. Run: `irm <your-install-url> | iex`
3. Verify:
   - `gitdf` command exists (alias for `Invoke-DotfilesGit`)
   - `gitdf status` works
   - Dotfiles are checked out in `$HOME`

### Conflict Test

1. Create a file that would conflict: `echo "test" > $HOME/.gitconfig`
2. Run the installer
3. Verify:
   - Original file backed up to `$HOME/.dotfiles-backup/<timestamp>/.gitconfig`
   - Checkout succeeds
   - New `.gitconfig` from repo is in place

### Windows Test

1. Open PowerShell (5.1 or 7)
2. Run installer
3. Verify `gitdf status` works

### Linux Test

1. Open PowerShell 7 (`pwsh`)
2. Run installer
3. Verify `gitdf status` works

### GUI Test

1. Run `gitdf gui`
2. Open `$HOME/.dotfiles-worktree` in Fork or another Git GUI
3. Verify you can see history and diffs

## Troubleshooting

### "gitdf: command not found"

Reload your profile:
```powershell
. $PROFILE
```

Or restart your shell.

### "Cannot checkout: files would be overwritten"

The installer should handle this automatically. If it doesn't:
```powershell
# See what would conflict
gitdf checkout 2>&1

# Manually back up and retry
mkdir ~/dotfiles-backup
mv ~/.gitconfig ~/dotfiles-backup/
gitdf checkout
```

### Profile Not Loading

Check your profile path:
```powershell
$PROFILE
Test-Path $PROFILE
```

Ensure the profile contains the function:
```powershell
Get-Content $PROFILE | Select-String "Invoke-DotfilesGit"
```

### GUI Shows Wrong Files

When using `gitdf gui`, the worktree is at a detached HEAD. If you need to see a specific branch:
```powershell
gitdf gui-remove
# Manually create worktree on a branch
git --git-dir="$HOME/.dotfiles" worktree add "$HOME/.dotfiles-worktree" main
```

Note: This prevents `gitdf` from using that branch directly.

## Design Decisions & Tradeoffs

### Why Not Symlinks?

- Windows requires admin rights for symlinks (SeCreateSymbolicLinkPrivilege)
- Some apps don't follow symlinks correctly
- Bare repo pattern is simpler and more portable

### Why Not Dotbot/Chezmoi/Stow?

- Additional dependencies
- More complex mental model
- This approach uses only Git (which you need anyway)

### Why PowerShell for Linux?

- Single codebase for Windows and Linux
- PowerShell 7 is cross-platform and mature
- If you need bash, the bare repo pattern works the same way with a bash alias

### GUI Worktree Limitations

- Can't have the same branch in both worktree and main checkout
- Extra disk space for file copies
- Need to manually sync between worktree and main if using both

## References

- [Atlassian: The best way to store your dotfiles](https://www.atlassian.com/git/tutorials/dotfiles)
- [Git Worktree Documentation](https://git-scm.com/docs/git-worktree)
- [PowerShell Profiles](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_profiles)

## License

MIT
