# Shoji

**A one-command terminal rice for Windows.** Pick one of 15 themes and a prompt style, and Shoji sets up Windows Terminal, PowerShell 7, Windows PowerShell, Git Bash, cmd and WSL to look the same and work better. Everything gets one shared prompt, one color theme, one Nerd Font, and the modern command-line tools that make a terminal fast to use.

Every file Shoji touches is backed up first. Shell configs are edited inside a marked block, so your own settings are left alone. `-Uninstall` removes exactly what Shoji added.

```powershell
irm https://raw.githubusercontent.com/speyyman/shoji/main/shoji.ps1 | iex
```

<!-- Add screenshots here: one per prompt style, and a grid of themes. -->

## What you get

| Where | What changes |
|---|---|
| **Windows Terminal** | Your theme as the color scheme, with all 15 Shoji schemes added so you can switch in Settings. A tab bar that matches the theme, a Nerd Font, padding, a bar cursor and slight transparency. PowerShell 7 opens by default, and Git Bash gets its own tab. WSL tabs start in your Linux home folder. |
| **Prompt** | [Starship](https://starship.rs) in three styles (`minimal`, `powerline` or `lean`), driven by one config file shared by every shell. It shows the folder, git branch and status, the Python/conda/Node/Rust/Go version, and how long slow commands took. |
| **PowerShell 7** | History predictions in a list as you type, syntax colors from your theme, icons in `ls`, Tab menu completion, fzf key bindings and zoxide. Conda is loaded the first time you use it, so it doesn't slow down every new tab. |
| **Windows PowerShell 5.1** | The same prompt, colors and zoxide. |
| **Git Bash** | The same prompt, aliases, zoxide and fzf. |
| **cmd** | The same prompt through [clink](https://chrisant996.github.io/clink/). |
| **WSL (Debian/Ubuntu)** | zsh with Oh My Zsh, `zsh-autosuggestions`, `zsh-syntax-highlighting` and `fzf-tab`, plus the same prompt and tools. |
| **git** | Syntax-highlighted diffs with line numbers through delta. |

**Tools installed with winget** (each is skipped if you already have it): PowerShell 7, Starship, zoxide, fzf, eza, bat, ripgrep, fd, lazygit, delta, yazi, fastfetch, clink and JetBrainsMono Nerd Font.

### Everyday shortcuts

| Keys / command | Does |
|---|---|
| `z <part of a folder name>` | Jump to a folder you've visited (`zi` to pick from a list) |
| `Ctrl+R` | Fuzzy-search command history |
| `Ctrl+T` | Fuzzy-find a file and insert its path |
| `Alt+C` | Fuzzy-find a folder and go into it |
| `l`, `ll`, `la`, `lt` | eza listing, long, with hidden files, tree |
| `bat <file>` | View a file with syntax highlighting |
| `lg` / `y` | lazygit / yazi |
| `Win+`` ` | Quake-style drop-down terminal |

## Themes

Run `.\shoji.ps1 -ListThemes` to see each theme as color swatches with a sample prompt.

| Dark | | Light |
|---|---|---|
| `catppuccin-mocha` | `rose-pine` | `catppuccin-latte` |
| `tokyo-night` | `kanagawa` | `rose-pine-dawn` |
| `gruvbox-dark` | `everforest` | `gruvbox-light` |
| `nord` | `solarized-dark` | |
| `dracula` | `monokai` | |
| `one-dark` | `ayu-mirage` | |

You can also pass `-Theme random`.

## Usage

Interactive (it asks you for a theme and a prompt style, then confirms before changing anything):

```powershell
.\shoji.ps1
```

If scripts are blocked on your machine:

```powershell
powershell -ExecutionPolicy Bypass -File .\shoji.ps1
```

With options, straight from the web:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/speyyman/shoji/main/shoji.ps1))) -Theme tokyo-night -Prompt powerline -Yes
```

| Option | Meaning |
|---|---|
| `-Theme <id>` | Theme id, list number or `random` |
| `-Prompt minimal\|powerline\|lean` | Prompt style |
| `-Skip <parts>` | Leave parts alone: `tools`, `font`, `terminal`, `pwsh`, `winps`, `gitbash`, `cmd`, `git`, `wsl` |
| `-FontSize <n>` | Windows Terminal font size (default 11) |
| `-Opacity <20-100>` | Windows Terminal background opacity (default 95) |
| `-Fetch` | Show a fastfetch system summary in each new shell |
| `-WslDistro <name>` | Configure a WSL distro other than the default |
| `-Yes` | Don't ask; use defaults (Kanagawa, minimal) for anything not given |
| `-DryRun` | Change nothing. Write every file to a preview folder and list the commands it would run |
| `-ListThemes` | Show the themes and exit |
| `-Uninstall` | Undo Shoji |

Switching themes later is just another run with `-Theme`. It rewrites Shoji's own blocks and leaves everything else alone.

## Safety

- **Nothing that's running gets interrupted.** Shoji doesn't restart Windows Terminal, the computer or WSL. Shells that are already open keep running, and new tabs pick up the changes.
- **Backups.** Before any file changes, a copy goes to `%LOCALAPPDATA%\Shoji\backups\<time>`. The first time Shoji replaces a whole file (Windows Terminal settings, `starship.toml`), the original is also kept in `%LOCALAPPDATA%\Shoji\originals`.
- **Your config stays yours.** In profiles and rc files, Shoji only writes between `# >>> shoji >>>` and `# <<< shoji <<<`. Anything you put outside that block survives re-runs and uninstalls.
- **Dry run first if you like.** `-DryRun` shows exactly what would happen.
- **WSL uses root only with your OK.** It installs packages with `wsl -u root`, which needs no password, and asks before doing it.

## Uninstall

```powershell
.\shoji.ps1 -Uninstall
```

This removes Shoji's blocks from every profile and rc file, deletes the clink prompt script, and puts back the original `starship.toml` and Windows Terminal settings. It also removes Shoji's git settings and lists the programs Shoji installed, with the `winget uninstall` command for each. Programs themselves stay installed. Windows Terminal settings go back to the copy taken on the first run, so changes you made in its Settings page afterwards are undone too (a backup of the newer file is kept).

## Requirements

- Windows 10 1809+ or Windows 11
- winget (the "App Installer" from the Microsoft Store), which is built into current Windows
- WSL is optional. Only Debian- and Ubuntu-based distros are configured.

## FAQ

**Icons show up as boxes.** Close every Windows Terminal window and open it again so it loads the Nerd Font. Other apps, such as the VS Code terminal, need their font set to `JetBrainsMono NF`.

**Why doesn't `ls` in PowerShell use eza?** PowerShell's `ls` returns objects you can pipe into other commands, and replacing it would break scripts. It gets icons instead, and `l`/`ll`/`la`/`lt` give you eza.

**Startup feels slow.** Most of the cost is Terminal-Icons (about 0.5s) and Starship (about 0.3s). Conda is already lazy-loaded. `-Fetch` adds fastfetch on top.

**Can I edit the prompt?** Yes. Edit `%USERPROFILE%\.config\starship.toml` (see the [Starship docs](https://starship.rs/config/)). Running Shoji again regenerates that file, but your original is kept in `originals`.

## Credits

Shoji is glue around excellent free software: [Starship](https://github.com/starship/starship), [Oh My Zsh](https://github.com/ohmyzsh/ohmyzsh), [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), [fzf-tab](https://github.com/Aloxaf/fzf-tab), [fzf](https://github.com/junegunn/fzf), [PSFzf](https://github.com/kelleyma49/PSFzf), [Terminal-Icons](https://github.com/devblackops/Terminal-Icons), [zoxide](https://github.com/ajeetdsouza/zoxide), [eza](https://github.com/eza-community/eza), [bat](https://github.com/sharkdp/bat), [fd](https://github.com/sharkdp/fd), [ripgrep](https://github.com/BurntSushi/ripgrep), [lazygit](https://github.com/jesseduffield/lazygit), [delta](https://github.com/dandavison/delta), [yazi](https://github.com/sxyazi/yazi), [fastfetch](https://github.com/fastfetch-cli/fastfetch), [clink](https://github.com/chrisant996/clink) and [Nerd Fonts](https://www.nerdfonts.com).

The color palettes come from their original projects: [Catppuccin](https://github.com/catppuccin/catppuccin), [Tokyo Night](https://github.com/folke/tokyonight.nvim), [Gruvbox](https://github.com/morhetz/gruvbox), [Nord](https://www.nordtheme.com), [Dracula](https://draculatheme.com), [One Dark](https://github.com/atom/atom/tree/master/packages/one-dark-syntax), [Rose Pine](https://rosepinetheme.com), [Kanagawa](https://github.com/rebelot/kanagawa.nvim), [Everforest](https://github.com/sainnhe/everforest), [Solarized](https://ethanschoonover.com/solarized/), Monokai by Wimer Hazenberg, and [Ayu](https://github.com/ayu-theme). Each belongs to its authors.

## License

[MIT](LICENSE)
