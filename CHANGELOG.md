# Changelog

## 1.0.0 - 2026-10-29

First release.

- 15 themes (12 dark, 3 light), all added to Windows Terminal as color schemes.
- Three Starship prompt styles: minimal, powerline and lean, from one config shared by every shell.
- Configures Windows Terminal, PowerShell 7, Windows PowerShell 5.1, Git Bash, cmd (clink), git (delta) and WSL (zsh, Oh My Zsh, three plugins).
- Installs the missing tools with winget and the WSL packages with apt.
- Conda is lazy-loaded in PowerShell, so it doesn't slow down every new tab.
- Managed config blocks, per-run backups, originals kept on first change, `-DryRun` and `-Uninstall`.
