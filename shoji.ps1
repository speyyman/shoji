<#
.SYNOPSIS
    Shoji - a one-command terminal rice for Windows.

.DESCRIPTION
    Installs and configures a themed, genuinely useful terminal setup across
    Windows Terminal, PowerShell 7, Windows PowerShell, Git Bash, cmd (via clink)
    and WSL (zsh + Oh My Zsh), all driven by one shared Starship prompt and one
    of 15 color themes.

    Every file Shoji touches is backed up first. Shell configs are edited inside
    a marked block, so your own settings outside it are left alone, and
    -Uninstall removes exactly what Shoji added.

.PARAMETER Theme
    Theme id (see -ListThemes), or "random". Asked interactively if omitted.

.PARAMETER Prompt
    Prompt style: minimal (two lines, plain colored text), powerline (colored
    segments), or lean (one short line). Asked interactively if omitted.

.PARAMETER Skip
    Parts to leave alone: tools, font, terminal, pwsh, winps, gitbash, cmd, git, wsl.

.PARAMETER FontSize
    Windows Terminal font size. Default 11.

.PARAMETER Opacity
    Windows Terminal background opacity, 20-100. Default 95.

.PARAMETER Fetch
    Show a fastfetch system summary when a new shell opens.

.PARAMETER WslDistro
    WSL distribution to configure. Defaults to your default distro.

.PARAMETER Yes
    Don't ask anything; use defaults for anything not given.

.PARAMETER DryRun
    Change nothing. Writes every file Shoji would create to a preview folder
    and lists the commands it would run.

.PARAMETER ListThemes
    Print the themes with color swatches and exit.

.PARAMETER Uninstall
    Remove Shoji's config blocks and restore the original files it replaced.

.EXAMPLE
    .\shoji.ps1
    Interactive: pick a theme and prompt style, confirm, install.

.EXAMPLE
    .\shoji.ps1 -Theme tokyo-night -Prompt powerline -Yes

.EXAMPLE
    .\shoji.ps1 -Theme gruvbox-dark -Skip wsl,cmd -DryRun

.LINK
    https://github.com/speyyman/shoji
#>
[CmdletBinding()]
param(
    [string]$Theme,
    [ValidateSet('minimal', 'powerline', 'lean')]
    [string]$Prompt,
    [ValidateSet('tools', 'font', 'terminal', 'pwsh', 'winps', 'gitbash', 'cmd', 'git', 'wsl')]
    [string[]]$Skip = @(),
    [ValidateRange(6, 32)]
    [int]$FontSize = 11,
    [ValidateRange(20, 100)]
    [int]$Opacity = 95,
    [switch]$Fetch,
    [string]$WslDistro,
    [switch]$Yes,
    [switch]$DryRun,
    [switch]$ListThemes,
    [switch]$Uninstall
)

Set-StrictMode -Version 1.0
$ErrorActionPreference = 'Stop'
# Functions that call native programs (winget, git, wsl, pwsh) set their own
# $ErrorActionPreference = 'Continue', because Windows PowerShell 5.1 turns
# any stderr line from a native program into a terminating error under 'Stop'.

$ShojiVersion = '1.0.0'
$Stamp        = Get-Date -Format 'yyyyMMdd-HHmmss'
$ShojiHome    = Join-Path $env:LOCALAPPDATA 'Shoji'
$BackupDir    = Join-Path $ShojiHome "backups\$Stamp"
$OriginalsDir = Join-Path $ShojiHome 'originals'
$StateFile    = Join-Path $ShojiHome 'state.json'
$PreviewDir   = Join-Path $env:TEMP "shoji-dryrun-$Stamp"
$WorkDir      = Join-Path $env:TEMP "shoji-$Stamp"
$Docs         = [Environment]::GetFolderPath('MyDocuments')
$BlockStart   = '# >>> shoji >>>'
$BlockEnd     = '# <<< shoji <<<'
$Esc          = [char]27

# Fixed ids so re-runs update the same Windows Terminal profiles instead of adding new ones.
$PwshProfileGuid    = '{5e3b0c8e-7a41-4f0b-9a52-1d3c6e8f2a71}'
$GitBashProfileGuid = '{8c1d4f2a-3b6e-4a9d-b7e0-2f5a9c1e6d43}'

$script:Installed = New-Object System.Collections.Generic.List[string]
$script:Notes     = New-Object System.Collections.Generic.List[string]

# ---------------------------------------------------------------------------
# Themes. Ansi order: black red green yellow blue purple cyan white, then the
# eight bright variants. Prompt and syntax accents come from the bright half.
# ---------------------------------------------------------------------------
$Themes = [ordered]@{
    'catppuccin-mocha' = @{ Name = 'Catppuccin Mocha'; Variant = 'dark'; Vibe = 'soft pastels on deep blue-grey'
        Background = '#1E1E2E'; Foreground = '#CDD6F4'; Cursor = '#F5E0DC'; Selection = '#45475A'
        Ansi = '#45475A #F38BA8 #A6E3A1 #F9E2AF #89B4FA #CBA6F7 #94E2D5 #BAC2DE #6C7086 #F38BA8 #A6E3A1 #F9E2AF #89B4FA #CBA6F7 #94E2D5 #A6ADC8' }
    'tokyo-night' = @{ Name = 'Tokyo Night'; Variant = 'dark'; Vibe = 'neon city lights on navy'
        Background = '#1A1B26'; Foreground = '#C0CAF5'; Cursor = '#C0CAF5'; Selection = '#283457'
        Ansi = '#15161E #F7768E #9ECE6A #E0AF68 #7AA2F7 #BB9AF7 #7DCFFF #A9B1D6 #565F89 #F7768E #9ECE6A #E0AF68 #7AA2F7 #BB9AF7 #7DCFFF #C0CAF5' }
    'gruvbox-dark' = @{ Name = 'Gruvbox Dark'; Variant = 'dark'; Vibe = 'warm retro browns and mustard'
        Background = '#282828'; Foreground = '#EBDBB2'; Cursor = '#EBDBB2'; Selection = '#504945'
        Ansi = '#282828 #CC241D #98971A #D79921 #458588 #B16286 #689D6A #A89984 #928374 #FB4934 #B8BB26 #FABD2F #83A598 #D3869B #8EC07C #EBDBB2' }
    'nord' = @{ Name = 'Nord'; Variant = 'dark'; Vibe = 'calm arctic blues'
        Background = '#2E3440'; Foreground = '#D8DEE9'; Cursor = '#D8DEE9'; Selection = '#434C5E'
        Ansi = '#3B4252 #BF616A #A3BE8C #EBCB8B #81A1C1 #B48EAD #88C0D0 #E5E9F0 #616E88 #BF616A #A3BE8C #EBCB8B #81A1C1 #B48EAD #8FBCBB #ECEFF4' }
    'dracula' = @{ Name = 'Dracula'; Variant = 'dark'; Vibe = 'high-contrast pinks and purples'
        Background = '#282A36'; Foreground = '#F8F8F2'; Cursor = '#F8F8F2'; Selection = '#44475A'
        Ansi = '#21222C #FF5555 #50FA7B #F1FA8C #BD93F9 #FF79C6 #8BE9FD #F8F8F2 #6272A4 #FF6E6E #69FF94 #FFFFA5 #D6ACFF #FF92DF #A4FFFF #FFFFFF' }
    'one-dark' = @{ Name = 'One Dark'; Variant = 'dark'; Vibe = 'balanced, neutral, nothing loud'
        Background = '#282C34'; Foreground = '#ABB2BF'; Cursor = '#528BFF'; Selection = '#3E4451'
        Ansi = '#282C34 #E06C75 #98C379 #E5C07B #61AFEF #C678DD #56B6C2 #ABB2BF #5C6370 #E06C75 #98C379 #E5C07B #61AFEF #C678DD #56B6C2 #FFFFFF' }
    'rose-pine' = @{ Name = 'Rose Pine'; Variant = 'dark'; Vibe = 'dusky purples, rose and gold'
        Background = '#191724'; Foreground = '#E0DEF4'; Cursor = '#E0DEF4'; Selection = '#403D52'
        Ansi = '#26233A #EB6F92 #31748F #F6C177 #9CCFD8 #C4A7E7 #EBBCBA #E0DEF4 #6E6A86 #EB6F92 #31748F #F6C177 #9CCFD8 #C4A7E7 #EBBCBA #E0DEF4' }
    'kanagawa' = @{ Name = 'Kanagawa'; Variant = 'dark'; Vibe = 'ink-wash blues, faded painterly accents'
        Background = '#1F1F28'; Foreground = '#DCD7BA'; Cursor = '#C8C093'; Selection = '#2D4F67'
        Ansi = '#16161D #C34043 #76946A #C0A36E #7E9CD8 #957FB8 #6A9589 #C8C093 #727169 #E46876 #98BB6C #E6C384 #7FB4CA #938AA9 #7AA89F #DCD7BA' }
    'everforest' = @{ Name = 'Everforest'; Variant = 'dark'; Vibe = 'forest greens, easy on the eyes'
        Background = '#2D353B'; Foreground = '#D3C6AA'; Cursor = '#D3C6AA'; Selection = '#475258'
        Ansi = '#475258 #E67E80 #A7C080 #DBBC7F #7FBBB3 #D699B6 #83C092 #D3C6AA #859289 #E67E80 #A7C080 #DBBC7F #7FBBB3 #D699B6 #83C092 #D3C6AA' }
    'solarized-dark' = @{ Name = 'Solarized Dark'; Variant = 'dark'; Vibe = 'the 2011 classic, deep teal'
        Background = '#002B36'; Foreground = '#839496'; Cursor = '#93A1A1'; Selection = '#073642'
        Ansi = '#073642 #DC322F #859900 #B58900 #268BD2 #D33682 #2AA198 #EEE8D5 #586E75 #CB4B16 #859900 #B58900 #268BD2 #6C71C4 #2AA198 #FDF6E3' }
    'monokai' = @{ Name = 'Monokai'; Variant = 'dark'; Vibe = 'punchy pink, lime and orange'
        Background = '#272822'; Foreground = '#F8F8F2'; Cursor = '#F8F8F0'; Selection = '#49483E'
        Ansi = '#272822 #F92672 #A6E22E #F4BF75 #66D9EF #AE81FF #A1EFE4 #F8F8F2 #75715E #F92672 #A6E22E #F4BF75 #66D9EF #AE81FF #A1EFE4 #F9F8F5' }
    'ayu-mirage' = @{ Name = 'Ayu Mirage'; Variant = 'dark'; Vibe = 'sunny accents on cool slate'
        Background = '#1F2430'; Foreground = '#CBCCC6'; Cursor = '#FFCC66'; Selection = '#33415E'
        Ansi = '#191E2A #ED8274 #A6CC70 #FAD07B #6DCBFA #CFBAFA #90E1C6 #C7C7C7 #707A8C #F28779 #BAE67E #FFD580 #73D0FF #D4BFFF #95E6CB #FFFFFF' }
    'catppuccin-latte' = @{ Name = 'Catppuccin Latte'; Variant = 'light'; Vibe = 'light pastels, daytime Catppuccin'
        Background = '#EFF1F5'; Foreground = '#4C4F69'; Cursor = '#DC8A78'; Selection = '#CCD0DA'
        Ansi = '#5C5F77 #D20F39 #40A02B #DF8E1D #1E66F5 #8839EF #179299 #ACB0BE #8C8FA1 #D20F39 #40A02B #DF8E1D #1E66F5 #8839EF #179299 #BCC0CC' }
    'rose-pine-dawn' = @{ Name = 'Rose Pine Dawn'; Variant = 'light'; Vibe = 'warm parchment with rose'
        Background = '#FAF4ED'; Foreground = '#575279'; Cursor = '#575279'; Selection = '#DFDAD9'
        Ansi = '#F2E9E1 #B4637A #286983 #EA9D34 #56949F #907AA9 #D7827E #575279 #9893A5 #B4637A #286983 #EA9D34 #56949F #907AA9 #D7827E #575279' }
    'gruvbox-light' = @{ Name = 'Gruvbox Light'; Variant = 'light'; Vibe = 'retro cream paper'
        Background = '#FBF1C7'; Foreground = '#3C3836'; Cursor = '#3C3836'; Selection = '#D5C4A1'
        Ansi = '#FBF1C7 #CC241D #98971A #D79921 #458588 #B16286 #689D6A #7C6F64 #928374 #9D0006 #79740E #B57614 #076678 #8F3F71 #427B58 #3C3836' }
}

$WingetTools = @(
    @{ Id = 'Microsoft.PowerShell';         Cmd = 'pwsh';      Why = 'PowerShell 7' }
    @{ Id = 'Starship.Starship';            Cmd = 'starship';  Why = 'the prompt' }
    @{ Id = 'ajeetdsouza.zoxide';           Cmd = 'zoxide';    Why = 'smarter cd' }
    @{ Id = 'junegunn.fzf';                 Cmd = 'fzf';       Why = 'fuzzy finder' }
    @{ Id = 'eza-community.eza';            Cmd = 'eza';       Why = 'better ls' }
    @{ Id = 'sharkdp.bat';                  Cmd = 'bat';       Why = 'better cat' }
    @{ Id = 'BurntSushi.ripgrep.MSVC';      Cmd = 'rg';        Why = 'fast search' }
    @{ Id = 'sharkdp.fd';                   Cmd = 'fd';        Why = 'better find' }
    @{ Id = 'JesseDuffield.lazygit';        Cmd = 'lazygit';   Why = 'git interface' }
    @{ Id = 'dandavison.delta';             Cmd = 'delta';     Why = 'pretty git diffs' }
    @{ Id = 'sxyazi.yazi';                  Cmd = 'yazi';      Why = 'terminal file manager' }
    @{ Id = 'Fastfetch-cli.Fastfetch';      Cmd = 'fastfetch'; Why = 'system info splash' }
)

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------
function Write-Title([string]$Text) { Write-Host ''; Write-Host "== $Text" -ForegroundColor Cyan }
function Write-Ok([string]$Text)    { Write-Host "   [ok] $Text" -ForegroundColor Green }
function Write-Info([string]$Text)  { Write-Host "   $Text" -ForegroundColor Gray }
function Write-Warn2([string]$Text) { Write-Host "   [!] $Text" -ForegroundColor Yellow; $script:Notes.Add($Text) }
function Write-Dry([string]$Text)   { Write-Host "   [dry-run] $Text" -ForegroundColor Magenta }

function Test-Vt {
    if ($env:WT_SESSION -or $env:TERM_PROGRAM) { return $true }
    try { return [bool]$Host.UI.SupportsVirtualTerminal } catch { return $false }
}

function Get-Rgb([string]$Hex) {
    $h = $Hex.TrimStart('#')
    return @([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
}

function Format-Bg([string]$Hex, [string]$Text) {
    $c = Get-Rgb $Hex
    return "$Esc[48;2;$($c[0]);$($c[1]);$($c[2])m$Text$Esc[0m"
}

function Format-OnBg([string]$Bg, [string]$Fg, [string]$Text) {
    $b = Get-Rgb $Bg; $f = Get-Rgb $Fg
    return "$Esc[48;2;$($b[0]);$($b[1]);$($b[2])m$Esc[38;2;$($f[0]);$($f[1]);$($f[2])m$Text"
}

function Confirm-Step([string]$Question, [bool]$Default = $true) {
    if ($Yes) { return $Default }
    $hint = if ($Default) { '[Y/n]' } else { '[y/N]' }
    $a = Read-Host "   $Question $hint"
    if ([string]::IsNullOrWhiteSpace($a)) { return $Default }
    return $a.Trim().ToLower().StartsWith('y')
}

function Use-Part([string]$Name) { return -not ($Skip -contains $Name) }

# ---------------------------------------------------------------------------
# Theme helpers
# ---------------------------------------------------------------------------
function Get-Palette([string]$Id) {
    $t = $Themes[$Id]
    $a = $t.Ansi -split ' '
    return @{
        Id = $Id; Name = $t.Name; Variant = $t.Variant
        bg = $t.Background; fg = $t.Foreground; cursor = $t.Cursor; sel = $t.Selection; ansi = $a
        muted = $a[8]; red = $a[9]; green = $a[10]; yellow = $a[11]; blue = $a[12]; purple = $a[13]; cyan = $a[14]
    }
}

function Show-Themes {
    $vt = Test-Vt
    $i = 0
    foreach ($id in $Themes.Keys) {
        $i++
        $p = Get-Palette $id
        $label = '{0,3}. {1,-18} {2,-5}' -f $i, $p.Name, $p.Variant
        if ($vt) {
            $sw = ($p.bg, $p.red, $p.green, $p.yellow, $p.blue, $p.purple, $p.cyan, $p.fg | ForEach-Object { Format-Bg $_ '   ' }) -join ''
            $arrow = [string][char]0x276F
            $demo = (Format-OnBg $p.bg $p.blue ' ~/site ') + (Format-OnBg $p.bg $p.purple 'main ') + (Format-OnBg $p.bg $p.yellow '[!1] ') + (Format-OnBg $p.bg $p.green "$arrow ") + "$Esc[0m"
            Write-Host "$label $sw  $demo  " -NoNewline
            Write-Host $Themes[$id].Vibe -ForegroundColor DarkGray
        }
        else {
            Write-Host "$label  $($Themes[$id].Vibe)"
        }
    }
}

function Resolve-Theme([string]$Value) {
    if ($Value -eq 'random') { return @($Themes.Keys)[(Get-Random -Maximum $Themes.Count)] }
    $keys = @($Themes.Keys)
    $n = 0
    if ([int]::TryParse($Value, [ref]$n) -and $n -ge 1 -and $n -le $keys.Count) { return $keys[$n - 1] }
    $norm = $Value.ToLower().Replace(' ', '-').Replace([string][char]0x00E9, 'e')
    if ($Themes.Contains($norm)) { return $norm }
    foreach ($k in $keys) { if ($Themes[$k].Name.ToLower() -eq $Value.ToLower()) { return $k } }
    return $null
}

function Get-FzfOptions($p) {
    return "--height 40% --layout=reverse --border " +
        "--color=fg:$($p.fg),bg:-1,hl:$($p.blue),fg+:$($p.fg),bg+:$($p.sel),hl+:$($p.cyan) " +
        "--color=info:$($p.yellow),prompt:$($p.purple),pointer:$($p.red),marker:$($p.green),spinner:$($p.purple),header:$($p.cyan),border:$($p.muted)"
}

function Expand-Template([string]$Text, [hashtable]$Values) {
    foreach ($k in $Values.Keys) { $Text = $Text.Replace("{{$k}}", [string]$Values[$k]) }
    return $Text
}

# ---------------------------------------------------------------------------
# File helpers: backups, originals, managed blocks, dry-run previews
# ---------------------------------------------------------------------------
function Get-FlatName([string]$Path) { return ($Path -replace '[:\\/]+', '_').Trim('_') }

function Save-Original([string]$Path) {
    if ($DryRun) { return }
    New-Item -ItemType Directory -Force -Path $OriginalsDir | Out-Null
    $flat = Join-Path $OriginalsDir (Get-FlatName $Path)
    if ((Test-Path $flat) -or (Test-Path "$flat.absent")) { return }
    if (Test-Path $Path) { Copy-Item $Path $flat -Force } else { New-Item -ItemType File -Path "$flat.absent" -Force | Out-Null }
}

function Backup-File([string]$Path) {
    if ($DryRun -or -not (Test-Path $Path)) { return }
    New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
    Copy-Item $Path (Join-Path $BackupDir (Get-FlatName $Path)) -Force
}

function Write-TextFile([string]$Path, [string]$Content, [switch]$Lf) {
    if ($Lf) { $Content = $Content -replace "`r`n", "`n" } else { $Content = $Content -replace "(?<!`r)`n", "`r`n" }
    $target = $Path
    if ($DryRun) {
        $target = Join-Path $PreviewDir (Get-FlatName $Path)
        Write-Dry "would write $Path  (preview: $target)"
    }
    else {
        Backup-File $Path
    }
    $dir = Split-Path $target -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($target, $Content, (New-Object Text.UTF8Encoding $false))
}

function Read-TextFile([string]$Path) {
    if (Test-Path $Path) { return [IO.File]::ReadAllText($Path) }
    return ''
}

function Remove-Block([string]$Text) {
    $pattern = '(?s)(\r?\n)?' + [regex]::Escape($BlockStart) + '.*?' + [regex]::Escape($BlockEnd) + '[^\n]*(\r?\n)?'
    return [regex]::Replace($Text, $pattern, "`n").TrimEnd()
}

function Set-Block([string]$Text, [string]$Block) {
    $clean = Remove-Block $Text
    if ($clean.Length -gt 0) { $clean += "`n`n" }
    return $clean + $Block.Trim() + "`n"
}

function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user;$env:LOCALAPPDATA\Microsoft\WindowsApps"
}

function Test-Cmd([string]$Name) { return [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

function Get-PwshPath {
    $c = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    foreach ($p in @("$env:ProgramFiles\PowerShell\7\pwsh.exe", "$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe")) {
        if (Test-Path $p) { return $p }
    }
    return $null
}

function Get-GitBashPath {
    foreach ($p in @("$env:ProgramFiles\Git\bin\bash.exe", "${env:ProgramFiles(x86)}\Git\bin\bash.exe", "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe")) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    return $null
}

function Get-CondaExe {
    foreach ($d in @('anaconda3', 'miniconda3', 'miniforge3', 'mambaforge')) {
        foreach ($root in @($HOME, $env:ProgramData, $env:LOCALAPPDATA)) {
            if (-not $root) { continue }
            $exe = Join-Path $root "$d\Scripts\conda.exe"
            if (Test-Path $exe) { return $exe }
        }
    }
    return $null
}

# ---------------------------------------------------------------------------
# JSON with comments (Windows Terminal allows // and /* */ and trailing commas)
# ---------------------------------------------------------------------------
function Remove-JsonComments([string]$Text) {
    $sb = New-Object System.Text.StringBuilder
    $i = 0; $n = $Text.Length; $inString = $false
    while ($i -lt $n) {
        $ch = $Text[$i]
        if ($inString) {
            [void]$sb.Append($ch)
            if ($ch -eq [char]'\' -and $i + 1 -lt $n) { [void]$sb.Append($Text[$i + 1]); $i += 2; continue }
            if ($ch -eq [char]'"') { $inString = $false }
            $i++; continue
        }
        if ($ch -eq [char]'"') { $inString = $true; [void]$sb.Append($ch); $i++; continue }
        if ($ch -eq [char]'/' -and $i + 1 -lt $n) {
            $next = $Text[$i + 1]
            if ($next -eq [char]'/') { while ($i -lt $n -and $Text[$i] -ne [char]"`n") { $i++ }; continue }
            if ($next -eq [char]'*') {
                $i += 2
                while ($i + 1 -lt $n -and -not ($Text[$i] -eq [char]'*' -and $Text[$i + 1] -eq [char]'/')) { $i++ }
                $i += 2; continue
            }
        }
        [void]$sb.Append($ch); $i++
    }
    return [regex]::Replace($sb.ToString(), ',(\s*[}\]])', '$1')
}

function Set-Prop($Object, [string]$Name, $Value) {
    $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
}

function Get-Prop($Object, [string]$Name) {
    if ($null -eq $Object) { return $null }
    $prop = $Object.PSObject.Properties[$Name]
    if ($prop) { return $prop.Value }
    return $null
}

# ---------------------------------------------------------------------------
# Generators
# ---------------------------------------------------------------------------
function New-StarshipConfig($p, [string]$Style) {
    $palette = @'
[palettes.shoji]
base = "{{bg}}"
surface = "{{sel}}"
fg = "{{fg}}"
muted = "{{muted}}"
red = "{{red}}"
green = "{{green}}"
yellow = "{{yellow}}"
blue = "{{blue}}"
purple = "{{purple}}"
cyan = "{{cyan}}"
'@
    $head = @'
"$schema" = 'https://starship.rs/config-schema.json'
# Generated by Shoji {{version}} ({{theme}}, {{style}} prompt). Re-run Shoji to regenerate.
palette = "shoji"
'@
    $character = @'
[character]
success_symbol = "[\u276f](bold green)"
error_symbol = "[\u276f](bold red)"
vimcmd_symbol = "[\u276e](bold purple)"
'@

    switch ($Style) {
        'minimal' {
            $body = @'
add_newline = true
format = """
$directory\
$git_branch\
$git_status\
$python\
$conda\
$nodejs\
$rust\
$golang\
$cmd_duration\
$line_break\
$character"""

[directory]
style = "bold blue"
read_only = " \uf023"
read_only_style = "red"
truncation_length = 3
truncate_to_repo = true
truncation_symbol = "\u2026/"

[git_branch]
format = "on [$symbol$branch]($style) "
symbol = "\ue0a0 "
style = "bold purple"

[git_status]
format = '([\[$all_status$ahead_behind\]]($style) )'
style = "yellow"

[python]
format = 'via [${symbol}${version}( \($virtualenv\))]($style) '
symbol = "\ue73c "
style = "yellow"

[conda]
format = "[$symbol$environment]($style) "
symbol = "\ue715 "
style = "cyan"
ignore_base = true

[nodejs]
format = "via [$symbol$version]($style) "
symbol = "\ue718 "
style = "green"

[rust]
format = "via [$symbol$version]($style) "
symbol = "\ue7a8 "
style = "red"

[golang]
format = "via [$symbol$version]($style) "
symbol = "\ue627 "
style = "cyan"

[cmd_duration]
min_time = 2000
format = "took [$duration]($style) "
style = "yellow"
'@
        }
        'powerline' {
            $body = @'
add_newline = true
format = """
[\ue0b6](blue)\
$directory\
[\ue0b0](fg:blue bg:purple)\
$git_branch\
$git_status\
[\ue0b0](fg:purple bg:surface)\
$python\
$conda\
$nodejs\
$rust\
$golang\
[\ue0b4](fg:surface)\
$cmd_duration\
$line_break\
$character"""

[directory]
style = "fg:base bg:blue"
format = "[ $path ]($style)[$read_only]($read_only_style)"
read_only = "\uf023 "
read_only_style = "fg:base bg:blue"
truncation_length = 3
truncate_to_repo = true
truncation_symbol = "\u2026/"

[git_branch]
format = "[ $symbol$branch ]($style)"
symbol = "\ue0a0 "
style = "fg:base bg:purple"

[git_status]
format = "[($all_status$ahead_behind )]($style)"
style = "fg:base bg:purple"

[python]
format = "[ ${symbol}${version} ]($style)"
symbol = "\ue73c "
style = "fg:fg bg:surface"

[conda]
format = "[ $symbol$environment ]($style)"
symbol = "\ue715 "
style = "fg:fg bg:surface"
ignore_base = true

[nodejs]
format = "[ $symbol$version ]($style)"
symbol = "\ue718 "
style = "fg:fg bg:surface"

[rust]
format = "[ $symbol$version ]($style)"
symbol = "\ue7a8 "
style = "fg:fg bg:surface"

[golang]
format = "[ $symbol$version ]($style)"
symbol = "\ue627 "
style = "fg:fg bg:surface"

[cmd_duration]
min_time = 2000
format = " took [$duration]($style)"
style = "yellow"
'@
        }
        'lean' {
            $body = @'
add_newline = false
format = "$directory$git_branch$git_status$conda$character"

[directory]
style = "bold blue"
format = "[$path]($style) "
truncation_length = 2
truncate_to_repo = true

[git_branch]
format = "[$branch]($style) "
style = "purple"

[git_status]
format = "([$all_status$ahead_behind]($style) )"
style = "yellow"

[conda]
format = "[$environment]($style) "
style = "cyan"
ignore_base = true
'@
        }
    }

    $text = ($head, $body, $character, $palette) -join "`n`n"
    return Expand-Template $text @{
        version = $ShojiVersion; theme = $p.Name; style = $Style
        bg = $p.bg; sel = $p.sel; fg = $p.fg; muted = $p.muted; red = $p.red; green = $p.green
        yellow = $p.yellow; blue = $p.blue; purple = $p.purple; cyan = $p.cyan
    }
}

function New-PowerShellBlock($p) {
    $block = @'
# >>> shoji >>>
# Managed by Shoji {{version}} ({{theme}}). Re-running Shoji rewrites this block,
# so put your own settings outside it.
{{conda}}
if (Get-Command starship -ErrorAction SilentlyContinue) {
    Invoke-Expression (&starship init powershell)
}
if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}
Import-Module Terminal-Icons -ErrorAction SilentlyContinue

if (Get-Module PSReadLine) {
    $shojiRl = (Get-Module PSReadLine).Version
    $shojiInteractive = -not [Console]::IsOutputRedirected
    $shojiColors = @{
        Command = '{{blue}}'; Parameter = '{{purple}}'; String = '{{green}}'; Number = '{{cyan}}'
        Variable = '{{yellow}}'; Keyword = '{{purple}}'; Type = '{{cyan}}'; Operator = '{{cyan}}'
        Comment = '{{muted}}'; Error = '{{red}}'
    }
    Set-PSReadLineOption -HistoryNoDuplicates
    if ($shojiRl -ge [version]'2.1.0') {
        $shojiColors.InlinePrediction = '{{muted}}'
        if ($shojiInteractive) { Set-PSReadLineOption -PredictionSource History }
    }
    if ($shojiRl -ge [version]'2.2.0') {
        $shojiColors.ListPrediction = '{{blue}}'
        if ($shojiInteractive) { Set-PSReadLineOption -PredictionViewStyle ListView }
    }
    try { Set-PSReadLineOption -Colors $shojiColors } catch { }
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    Remove-Variable shojiRl, shojiInteractive, shojiColors
}

if (Get-Command fzf -ErrorAction SilentlyContinue) {
    if (Get-Command fd -ErrorAction SilentlyContinue) {
        $env:FZF_DEFAULT_COMMAND = 'fd --type f --hidden --exclude .git'
    }
    $env:FZF_DEFAULT_OPTS = '{{fzf}}'
    if (Import-Module PSFzf -ErrorAction SilentlyContinue -PassThru) {
        Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t' -PSReadlineChordReverseHistory 'Ctrl+r'
        Set-PSReadLineKeyHandler -Key Alt+c -ScriptBlock { Invoke-FuzzySetLocation }
    }
}

$env:BAT_THEME = 'ansi'

# eza listings. Plain ls stays Get-ChildItem so piping objects keeps working.
if (Get-Command eza -ErrorAction SilentlyContinue) {
    function l  { eza --icons --group-directories-first @args }
    function ll { eza -l --icons --git --group-directories-first @args }
    function la { eza -la --icons --git --group-directories-first @args }
    function lt { eza --tree --icons --level=2 @args }
}
if (Get-Command lazygit -ErrorAction SilentlyContinue) { function lg { lazygit @args } }
if (Get-Command yazi -ErrorAction SilentlyContinue) { function y { yazi @args } }
{{fetch}}
# <<< shoji <<<
'@
    $conda = ''
    $condaExe = Get-CondaExe
    if ($condaExe) {
        $q = $condaExe.Replace("'", "''")
        $conda = @"

# conda, loaded on first use: its hook costs about two seconds per shell.
# The first ``conda ...`` runs the real hook (which activates base), then the command.
if (Test-Path '$q') {
    function conda {
        Remove-Item Function:\conda
        (& '$q' 'shell.powershell' 'hook') | Out-String | Where-Object { `$_ } | Invoke-Expression
        conda @args
    }
}

"@
    }
    $fetch = ''
    if ($Fetch) {
        $fetch = "if ((Get-Command fastfetch -ErrorAction SilentlyContinue) -and -not [Console]::IsOutputRedirected) { fastfetch }"
    }
    return Expand-Template $block @{
        version = $ShojiVersion; theme = $p.Name; conda = $conda; fetch = $fetch; fzf = (Get-FzfOptions $p)
        blue = $p.blue; purple = $p.purple; green = $p.green; cyan = $p.cyan; yellow = $p.yellow; muted = $p.muted; red = $p.red
    }
}

function New-BashBlock($p) {
    $block = @'
# >>> shoji >>>
# Managed by Shoji {{version}} ({{theme}}). Re-running Shoji rewrites this block.
export BAT_THEME="ansi"
export FZF_DEFAULT_OPTS="{{fzf}}"
command -v fd >/dev/null 2>&1 && export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
if command -v eza >/dev/null 2>&1; then
  alias l='eza --icons --group-directories-first'
  alias ll='eza -l --icons --git --group-directories-first'
  alias la='eza -la --icons --git --group-directories-first'
  alias lt='eza --tree --icons --level=2'
fi
command -v lazygit >/dev/null 2>&1 && alias lg='lazygit'
fzf --bash >/dev/null 2>&1 && eval "$(fzf --bash)"
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"
command -v starship >/dev/null 2>&1 && eval "$(starship init bash)"
{{fetch}}
# <<< shoji <<<
'@
    $fetch = if ($Fetch) { '[ -t 1 ] && command -v fastfetch >/dev/null 2>&1 && fastfetch' } else { '' }
    return Expand-Template $block @{ version = $ShojiVersion; theme = $p.Name; fzf = (Get-FzfOptions $p); fetch = $fetch }
}

function New-ZshBlock($p, [string]$StarshipPath) {
    $block = @'
# >>> shoji >>>
# Managed by Shoji {{version}} ({{theme}}). Re-running Shoji rewrites this block,
# so put your own settings outside it.
export ZSH="${ZSH:-$HOME/.oh-my-zsh}"
if (( ! ${+functions[omz]} )) && [ -f "$ZSH/oh-my-zsh.sh" ]; then
  ZSH_THEME=""
  plugins=(git sudo)
  source "$ZSH/oh-my-zsh.sh"
fi
(( ${+functions[compdef]} )) || { autoload -Uz compinit && compinit; }

_shoji_plug="${ZSH_CUSTOM:-$ZSH/custom}/plugins"
[ -f "$_shoji_plug/fzf-tab/fzf-tab.plugin.zsh" ] && source "$_shoji_plug/fzf-tab/fzf-tab.plugin.zsh"
[ -f "$_shoji_plug/zsh-autosuggestions/zsh-autosuggestions.zsh" ] && source "$_shoji_plug/zsh-autosuggestions/zsh-autosuggestions.zsh"
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg={{muted}}'

HISTSIZE=50000
SAVEHIST=50000
setopt HIST_IGNORE_ALL_DUPS HIST_REDUCE_BLANKS SHARE_HISTORY

# Debian and Ubuntu install bat and fd under other names
command -v bat >/dev/null || { command -v batcat >/dev/null && alias bat='batcat'; }
command -v fd >/dev/null || { command -v fdfind >/dev/null && alias fd='fdfind'; }
if command -v eza >/dev/null; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -l --icons --git --group-directories-first'
  alias la='eza -la --icons --git --group-directories-first'
  alias tree='eza --tree --icons --level=2'
fi
command -v lazygit >/dev/null && alias lg='lazygit'
command -v yazi >/dev/null && alias y='yazi'
export BAT_THEME="ansi"

if command -v fdfind >/dev/null; then
  export FZF_DEFAULT_COMMAND='fdfind --type f --hidden --exclude .git'
elif command -v fd >/dev/null; then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
fi
export FZF_CTRL_T_COMMAND="${FZF_DEFAULT_COMMAND:-}"
export FZF_DEFAULT_OPTS="{{fzf}}"
if fzf --zsh >/dev/null 2>&1; then
  source <(fzf --zsh)
elif [ -f /usr/share/doc/fzf/examples/key-bindings.zsh ]; then
  source /usr/share/doc/fzf/examples/key-bindings.zsh
fi
zstyle ':completion:*' menu no
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always --icons $realpath 2>/dev/null || ls -1 $realpath'

command -v zoxide >/dev/null && eval "$(zoxide init zsh)"
export STARSHIP_CONFIG='{{starship}}'
command -v starship >/dev/null && eval "$(starship init zsh)"
{{fetch}}
# syntax highlighting has to load last
[ -f "$_shoji_plug/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ] && source "$_shoji_plug/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
unset _shoji_plug
# <<< shoji <<<
'@
    $fetch = if ($Fetch) { '[ -t 1 ] && command -v fastfetch >/dev/null && fastfetch' } else { '' }
    return Expand-Template $block @{
        version = $ShojiVersion; theme = $p.Name; fzf = (Get-FzfOptions $p); muted = $p.muted
        starship = $StarshipPath; fetch = $fetch
    }
}

# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------
function Install-Tools {
    $ErrorActionPreference = 'Continue'
    Write-Title 'Tools'
    if (-not (Test-Cmd 'winget')) {
        Write-Warn2 'winget is missing. Install "App Installer" from the Microsoft Store, then run Shoji again.'
        return
    }
    $wanted = @($WingetTools)
    if (-not (Test-Cmd 'wt') -and (Use-Part 'terminal')) {
        $wanted = @(@{ Id = 'Microsoft.WindowsTerminal'; Cmd = 'wt'; Why = 'Windows Terminal' }) + $wanted
    }
    if (Use-Part 'cmd') {
        $wanted += @{ Id = 'chrisant996.Clink'; Cmd = '__clink'; Why = 'prompt and completion for cmd' }
    }
    foreach ($t in $wanted) {
        $present = if ($t.Cmd -eq '__clink') { [bool](Get-ClinkDir) } else { Test-Cmd $t.Cmd }
        if ($present) { Write-Ok "$($t.Id) already installed"; continue }
        if ($DryRun) { Write-Dry "would run: winget install --id $($t.Id) -e  ($($t.Why))"; continue }
        Write-Info "installing $($t.Id) ($($t.Why))..."
        & winget install --id $t.Id -e --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Null
        if ($LASTEXITCODE -eq 0) { Write-Ok $t.Id; $script:Installed.Add($t.Id) }
        else { Write-Warn2 "winget could not install $($t.Id) (exit $LASTEXITCODE). Try: winget install --id $($t.Id) -e" }
    }
    Update-SessionPath
}

function Get-NerdFontFace {
    try {
        Add-Type -AssemblyName System.Drawing
        $names = (New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name }
        foreach ($pref in @('JetBrainsMono NF', 'JetBrainsMono Nerd Font', 'CaskaydiaCove NF', 'CaskaydiaCove Nerd Font', 'FiraCode Nerd Font', 'Hack Nerd Font')) {
            if ($names -contains $pref) { return $pref }
        }
        $any = $names | Where-Object { $_ -match ' (NF|Nerd Font)$' } | Select-Object -First 1
        if ($any) { return $any }
    } catch { }
    $userFonts = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
    if (Get-ChildItem $userFonts -Filter 'JetBrainsMonoNerdFont-*' -ErrorAction SilentlyContinue) { return 'JetBrainsMono NF' }
    return $null
}

function Install-Font {
    $ErrorActionPreference = 'Continue'
    Write-Title 'Font'
    $face = Get-NerdFontFace
    if ($face) { Write-Ok "Nerd Font found: $face"; return $face }
    if ($DryRun) { Write-Dry 'would run: winget install --id DEVCOM.JetBrainsMonoNerdFont -e'; return 'JetBrainsMono NF' }
    if (-not (Test-Cmd 'winget')) { Write-Warn2 'No Nerd Font and no winget. Install one from https://www.nerdfonts.com, or icons will show as boxes.'; return $null }
    Write-Info 'installing JetBrainsMono Nerd Font...'
    & winget install --id DEVCOM.JetBrainsMonoNerdFont -e --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Null
    if ($LASTEXITCODE -eq 0) { Write-Ok 'JetBrainsMono Nerd Font'; $script:Installed.Add('DEVCOM.JetBrainsMonoNerdFont'); return 'JetBrainsMono NF' }
    Write-Warn2 'The Nerd Font install failed. Icons will show as boxes until one is installed.'
    return $null
}

function Set-Starship($p, [string]$Style) {
    Write-Title 'Starship prompt'
    $path = Join-Path $HOME '.config\starship.toml'
    Save-Original $path
    Write-TextFile $path (New-StarshipConfig $p $Style) -Lf
    if (-not $DryRun) { Write-Ok "$path ($Style)" }
    return $path
}

function Set-PowerShell7($p) {
    $ErrorActionPreference = 'Continue'
    Write-Title 'PowerShell 7'
    $pwsh = Get-PwshPath
    if (-not $pwsh) { Write-Warn2 'PowerShell 7 is not installed, so its profile was skipped.'; return }
    if ($DryRun) { Write-Dry 'would install modules Terminal-Icons and PSFzf for PowerShell 7 (CurrentUser)' }
    else {
        $cmd = "foreach (`$m in 'Terminal-Icons','PSFzf') { if (-not (Get-Module -ListAvailable `$m)) { Install-Module `$m -Scope CurrentUser -Force -AllowClobber -Repository PSGallery } }"
        & $pwsh -NoProfile -NonInteractive -Command $cmd 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { Write-Ok 'modules Terminal-Icons, PSFzf' } else { Write-Warn2 'Could not install Terminal-Icons/PSFzf. Icons and fzf key bindings will be missing in PowerShell.' }
    }
    $profilePath = Join-Path $Docs 'PowerShell\Microsoft.PowerShell_profile.ps1'
    Write-TextFile $profilePath (Set-Block (Read-TextFile $profilePath) (New-PowerShellBlock $p))
    if (-not $DryRun) { Write-Ok $profilePath }
}

function Set-WindowsPowerShell($p) {
    Write-Title 'Windows PowerShell 5.1'
    $profilePath = Join-Path $Docs 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'
    Write-TextFile $profilePath (Set-Block (Read-TextFile $profilePath) (New-PowerShellBlock $p))
    if (-not $DryRun) { Write-Ok "$profilePath (prompt, zoxide, colors; icons and fzf need PowerShell 7)" }
}

function Set-GitBash($p) {
    Write-Title 'Git Bash'
    if (-not (Get-GitBashPath)) { Write-Info 'Git for Windows not found, skipped.'; return }
    $rc = Join-Path $HOME '.bashrc'
    Write-TextFile $rc (Set-Block (Read-TextFile $rc) (New-BashBlock $p)) -Lf
    $bp = Join-Path $HOME '.bash_profile'
    $bpText = Read-TextFile $bp
    if ($bpText -notmatch '\.bashrc') {
        $loader = "$BlockStart`n# Load ~/.bashrc in Git Bash login shells (added by Shoji)`n[ -f ~/.bashrc ] && . ~/.bashrc`n$BlockEnd"
        Write-TextFile $bp (Set-Block $bpText $loader) -Lf
    }
    if (-not $DryRun) { Write-Ok $rc }
}

function Get-ClinkDir {
    foreach ($d in @("${env:ProgramFiles(x86)}\clink", "$env:ProgramFiles\clink", "$env:LOCALAPPDATA\Programs\clink")) {
        if ($d -and (Test-Path (Join-Path $d 'clink.bat'))) { return $d }
    }
    return $null
}

function Set-Cmd {
    Write-Title 'cmd (clink)'
    if (-not (Get-ClinkDir) -and -not $DryRun) { Write-Info 'clink not installed, skipped.'; return }
    $lua = Join-Path $env:LOCALAPPDATA 'clink\starship.lua'
    $content = "-- Added by Shoji: Starship prompt for cmd`nload(io.popen('starship init cmd'):read(`"*a`"))()`n"
    Write-TextFile $lua $content -Lf
    if (-not $DryRun) { Write-Ok "$lua (open a new cmd window to see it)" }
}

$GitSettings = [ordered]@{
    'core.pager'             = 'delta'
    'interactive.diffFilter' = 'delta --color-only'
    'delta.navigate'         = 'true'
    'delta.line-numbers'     = 'true'
    'merge.conflictStyle'    = 'zdiff3'
}

function Set-Git($p) {
    $ErrorActionPreference = 'Continue'
    Write-Title 'git'
    if (-not (Test-Cmd 'git')) { Write-Info 'git not found, skipped.'; return }
    if (-not (Test-Cmd 'delta') -and -not $DryRun) { Write-Info 'delta not installed, skipped.'; return }
    $settings = [ordered]@{}
    foreach ($k in $GitSettings.Keys) { $settings[$k] = $GitSettings[$k] }
    $settings['delta.light'] = if ($p.Variant -eq 'light') { 'true' } else { 'false' }
    foreach ($k in $settings.Keys) {
        if ($DryRun) { Write-Dry "would run: git config --global $k `"$($settings[$k])`""; continue }
        $current = & git config --global --get $k 2>&1 | Where-Object { $_ -is [string] }
        if ($current -and $current -ne $settings[$k] -and $k -eq 'core.pager') {
            if (-not (Confirm-Step "git already uses '$current' as its pager. Replace it with delta?" $false)) { Write-Info 'kept your git pager'; return }
        }
        & git config --global $k $settings[$k]
    }
    if (-not $DryRun) { Write-Ok 'git diffs now go through delta' }
}

function Get-WtSettingsPaths {
    $paths = @()
    foreach ($pkg in @('Microsoft.WindowsTerminal_8wekyb3d8bbwe', 'Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe')) {
        $f = Join-Path $env:LOCALAPPDATA "Packages\$pkg\LocalState\settings.json"
        if ((Test-Path $f) -or (Test-Path (Split-Path $f -Parent))) { $paths += $f }
    }
    $unpackaged = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\settings.json'
    if (Test-Path $unpackaged) { $paths += $unpackaged }
    return $paths
}

function Set-WindowsTerminal($p, [string]$FontFace) {
    Write-Title 'Windows Terminal'
    $paths = @(Get-WtSettingsPaths)
    if ($paths.Count -eq 0) { Write-Warn2 'Windows Terminal settings not found. Open Windows Terminal once, then run Shoji again.'; return }

    foreach ($path in $paths) {
        $raw = Read-TextFile $path
        if ([string]::IsNullOrWhiteSpace($raw)) { $s = New-Object PSObject }
        else {
            try { $s = (Remove-JsonComments $raw) | ConvertFrom-Json }
            catch { Write-Warn2 "Could not read $path ($($_.Exception.Message)). Left it alone."; continue }
        }

        # All Shoji themes as color schemes, so they can be switched in Settings too.
        $schemeNames = @($Themes.Keys | ForEach-Object { $Themes[$_].Name })
        $kept = @(@(Get-Prop $s 'schemes') | Where-Object { $_ -and ($schemeNames -notcontains $_.name) })
        $ours = foreach ($id in $Themes.Keys) {
            $t = Get-Palette $id
            $a = $t.ansi
            [ordered]@{
                name = $t.Name; background = $t.bg; foreground = $t.fg; cursorColor = $t.cursor; selectionBackground = $t.sel
                black = $a[0]; red = $a[1]; green = $a[2]; yellow = $a[3]; blue = $a[4]; purple = $a[5]; cyan = $a[6]; white = $a[7]
                brightBlack = $a[8]; brightRed = $a[9]; brightGreen = $a[10]; brightYellow = $a[11]
                brightBlue = $a[12]; brightPurple = $a[13]; brightCyan = $a[14]; brightWhite = $a[15]
            }
        }
        Set-Prop $s 'schemes' @($kept + $ours)

        # Window theme: tab row in the theme's background color.
        $keptThemes = @(@(Get-Prop $s 'themes') | Where-Object { $_ -and $_.name -ne 'Shoji' })
        $wtTheme = [ordered]@{
            name   = 'Shoji'
            window = [ordered]@{ applicationTheme = $p.Variant }
            tabRow = [ordered]@{ background = "$($p.bg)FF"; unfocusedBackground = "$($p.bg)FF" }
            tab    = [ordered]@{ background = 'terminalBackground'; unfocusedBackground = '#00000000'; showCloseButton = 'hover' }
        }
        Set-Prop $s 'themes' @($keptThemes + $wtTheme)
        Set-Prop $s 'theme' 'Shoji'

        # Profiles: older settings files use a plain array.
        $profiles = Get-Prop $s 'profiles'
        if ($null -eq $profiles) { $profiles = New-Object PSObject; Set-Prop $profiles 'list' @() }
        elseif ($profiles -is [array]) { $list = $profiles; $profiles = New-Object PSObject; Set-Prop $profiles 'list' $list }
        $defaults = Get-Prop $profiles 'defaults'
        if ($null -eq $defaults -or $defaults -is [array]) { $defaults = New-Object PSObject }
        Set-Prop $defaults 'colorScheme' $p.Name
        if ($FontFace) {
            $font = Get-Prop $defaults 'font'
            if ($null -eq $font) { $font = New-Object PSObject }
            Set-Prop $font 'face' $FontFace
            Set-Prop $font 'size' $FontSize
            Set-Prop $defaults 'font' $font
        }
        Set-Prop $defaults 'padding' '10'
        Set-Prop $defaults 'cursorShape' 'bar'
        Set-Prop $defaults 'opacity' $Opacity
        Set-Prop $defaults 'useAcrylic' $false
        Set-Prop $profiles 'defaults' $defaults

        $list = @(@(Get-Prop $profiles 'list') | Where-Object { $_ })

        # PowerShell 7 as the default tab.
        if (Get-PwshPath) {
            $existing = $list | Where-Object {
                ((Get-Prop $_ 'source') -eq 'Windows.Terminal.PowershellCore' -or (Get-Prop $_ 'commandline') -match 'pwsh(\.exe)?') -and
                -not (Get-Prop $_ 'hidden')
            } | Select-Object -First 1
            if ($existing) { $pwshGuid = $existing.guid }
            else {
                $list = @([pscustomobject][ordered]@{
                    guid = $PwshProfileGuid; name = 'PowerShell 7'; commandline = 'pwsh.exe -NoLogo'
                    icon = 'ms-appx:///ProfileIcons/pwsh.png'; startingDirectory = '%USERPROFILE%'; hidden = $false
                }) + $list
                $disabled = @(@(Get-Prop $s 'disabledProfileSources') | Where-Object { $_ })
                if ($disabled -notcontains 'Windows.Terminal.PowershellCore') { Set-Prop $s 'disabledProfileSources' @($disabled + 'Windows.Terminal.PowershellCore') }
                $pwshGuid = $PwshProfileGuid
            }
            Set-Prop $s 'defaultProfile' $pwshGuid
        }

        # Git Bash tab.
        $gitBash = Get-GitBashPath
        if ($gitBash -and -not ($list | Where-Object { (Get-Prop $_ 'commandline') -match 'bash\.exe' -or $_.guid -eq $GitBashProfileGuid })) {
            $gitRoot = Split-Path (Split-Path $gitBash -Parent) -Parent
            $icon = @("$gitRoot\ucrt64\share\git\git-for-windows.ico", "$gitRoot\mingw64\share\git\git-for-windows.ico") | Where-Object { Test-Path $_ } | Select-Object -First 1
            $entry = [pscustomobject][ordered]@{ guid = $GitBashProfileGuid; name = 'Git Bash'; commandline = "`"$gitBash`" -i -l"; startingDirectory = '%USERPROFILE%'; hidden = $false }
            if ($icon) { Set-Prop $entry 'icon' $icon }
            $list = @($list) + @($entry)
        }

        # WSL tabs start in the Linux home folder instead of the Windows one.
        foreach ($item in $list) {
            if ((Get-Prop $item 'source') -eq 'Microsoft.WSL' -and -not (Get-Prop $item 'startingDirectory')) { Set-Prop $item 'startingDirectory' '~' }
        }
        Set-Prop $profiles 'list' @($list)
        Set-Prop $s 'profiles' $profiles

        Save-Original $path
        Write-TextFile $path ($s | ConvertTo-Json -Depth 64)
        if (-not $DryRun) { Write-Ok "$path ($($p.Name), $FontFace $FontSize, opacity $Opacity)" }
    }
}

function Convert-ToWslPath([string]$WinPath) {
    $drive = $WinPath.Substring(0, 1).ToLower()
    return "/mnt/$drive" + $WinPath.Substring(2).Replace('\', '/')
}

function Invoke-Wsl([string[]]$WslArgs) {
    $ErrorActionPreference = 'Continue'
    $base = @()
    if ($WslDistro) { $base = @('-d', $WslDistro) }
    $out = & wsl.exe @($base + $WslArgs) 2>&1
    return @{ Code = $LASTEXITCODE; Out = ($out | Out-String) }
}

function Set-Wsl($p, [string]$StarshipPath) {
    Write-Title 'WSL (zsh + Oh My Zsh)'
    if (-not (Test-Cmd 'wsl')) { Write-Info 'WSL not installed, skipped.'; return }
    $probe = Invoke-Wsl @('-e', 'sh', '-c', 'command -v apt-get >/dev/null && echo APT; whoami')
    if ($probe.Code -ne 0) { Write-Info 'No working WSL distribution, skipped.'; return }
    $lines = @($probe.Out -split "`r?`n" | Where-Object { $_.Trim() })
    if ($lines -notcontains 'APT') { Write-Warn2 'Your WSL distro has no apt (Shoji supports Debian and Ubuntu). Skipped WSL.'; return }
    $user = $lines[-1].Trim()
    if ($user -eq 'root') { Write-Warn2 'Your WSL default user is root; configuring root.' }

    $starshipWsl = Convert-ToWslPath $StarshipPath
    $block = New-ZshBlock $p $starshipWsl

    if ($DryRun) {
        Write-Dry 'would install (as WSL root): zsh git curl unzip fzf bat ripgrep fd-find eza zoxide lazygit git-delta, plus Starship'
        Write-Dry "would set zsh as the default shell for $user, install Oh My Zsh and 3 plugins"
        Write-TextFile 'wsl\~\.zshrc' $block -Lf
        return
    }
    if (-not (Confirm-Step "Install packages in WSL as root (through 'wsl -u root', no password) and make zsh the default shell for $user?")) {
        Write-Info 'skipped WSL'; return
    }

    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    $workWsl = Convert-ToWslPath $WorkDir
    $extra = if ($Fetch) { 'fastfetch' } else { '' }

    $rootScript = @'
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null 2>&1
for p in zsh git curl unzip fzf bat ripgrep fd-find eza zoxide lazygit git-delta {{extra}}; do
  if dpkg -s "$p" >/dev/null 2>&1; then echo "have $p"
  elif apt-get install -y -qq "$p" >/dev/null 2>&1; then echo "installed $p"
  else echo "unavailable $p"; fi
done
command -v starship >/dev/null || { curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b /usr/local/bin >/dev/null 2>&1 && echo "installed starship"; }
command -v zsh >/dev/null && chsh -s "$(command -v zsh)" "{{user}}" && echo "default shell zsh"
'@
    $userScript = @'
cd ~
had=0; [ -f ~/.zshrc ] && had=1
if [ ! -d ~/.oh-my-zsh ]; then
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended >/dev/null 2>&1 && echo "installed oh-my-zsh"
  # Oh My Zsh writes a template .zshrc; Shoji's block replaces it when there was none before.
  [ "$had" = 0 ] && [ -f ~/.zshrc ] && : > ~/.zshrc
fi
Z="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins"
mkdir -p "$Z"
for repo in zsh-users/zsh-autosuggestions zsh-users/zsh-syntax-highlighting Aloxaf/fzf-tab; do
  d="$Z/${repo#*/}"
  [ -d "$d" ] || { git clone -q --depth 1 "https://github.com/$repo" "$d" && echo "installed ${repo#*/}"; }
done
if command -v delta >/dev/null; then
  git config --global core.pager delta
  git config --global interactive.diffFilter "delta --color-only"
  git config --global delta.navigate true
  git config --global delta.line-numbers true
  git config --global delta.light {{light}}
  git config --global merge.conflictStyle zdiff3
fi
[ -f ~/.zshrc ] && cp ~/.zshrc ~/.zshrc.shoji-{{stamp}}.bak
cp ~/.zshrc "{{work}}/zshrc.current" 2>/dev/null || : > "{{work}}/zshrc.current"
'@
    $vals = @{ extra = $extra; user = $user; stamp = $Stamp; work = $workWsl; light = $(if ($p.Variant -eq 'light') { 'true' } else { 'false' }) }
    [IO.File]::WriteAllText((Join-Path $WorkDir 'root.sh'), ((Expand-Template $rootScript $vals) -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
    [IO.File]::WriteAllText((Join-Path $WorkDir 'user.sh'), ((Expand-Template $userScript $vals) -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))

    Write-Info 'installing packages in WSL (this can take a few minutes)...'
    $r = Invoke-Wsl @('-u', 'root', '-e', 'bash', "$workWsl/root.sh")
    foreach ($l in ($r.Out -split "`r?`n" | Where-Object { $_ -match '^(installed|unavailable|default)' })) { Write-Info "  $l" }
    $r = Invoke-Wsl @('-e', 'bash', "$workWsl/user.sh")
    if ($r.Code -ne 0) { Write-Warn2 "The WSL user setup reported a problem: $($r.Out.Trim())" }
    foreach ($l in ($r.Out -split "`r?`n" | Where-Object { $_ -match '^installed' })) { Write-Info "  $l" }

    $current = Read-TextFile (Join-Path $WorkDir 'zshrc.current')
    [IO.File]::WriteAllText((Join-Path $WorkDir 'zshrc.new'), ((Set-Block $current $block) -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
    $r = Invoke-Wsl @('-e', 'sh', '-c', "cp '$workWsl/zshrc.new' ~/.zshrc")
    if ($r.Code -eq 0) { Write-Ok "~/.zshrc for $user (old copy kept as ~/.zshrc.shoji-$Stamp.bak)" }
    else { Write-Warn2 "Could not write ~/.zshrc in WSL: $($r.Out.Trim())" }
}

function Save-State($p, [string]$Style) {
    if ($DryRun) { return }
    $old = $null
    if (Test-Path $StateFile) { try { $old = Get-Content $StateFile -Raw | ConvertFrom-Json } catch { } }
    $installed = @()
    if ($old -and (Get-Prop $old 'installedPackages')) { $installed = @($old.installedPackages) }
    $installed = @(@($installed) + @($script:Installed) | Select-Object -Unique)
    $state = [ordered]@{
        version = $ShojiVersion; theme = $p.Id; prompt = $Style; updated = (Get-Date).ToString('s')
        skipped = @($Skip); installedPackages = $installed
    }
    New-Item -ItemType Directory -Force -Path $ShojiHome | Out-Null
    [IO.File]::WriteAllText($StateFile, ($state | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
}

# ---------------------------------------------------------------------------
# Uninstall
# ---------------------------------------------------------------------------
function Restore-Original([string]$Path) {
    $flat = Join-Path $OriginalsDir (Get-FlatName $Path)
    if (Test-Path $flat) { Backup-File $Path; Copy-Item $flat $Path -Force; Write-Ok "restored $Path"; return }
    if (Test-Path "$flat.absent") {
        if (Test-Path $Path) { Backup-File $Path; Remove-Item $Path -Force; Write-Ok "removed $Path (it did not exist before Shoji)" }
        return
    }
    Write-Info "no original saved for $Path, left it as it is"
}

function Remove-BlockFromFile([string]$Path, [switch]$Lf) {
    if (-not (Test-Path $Path)) { return }
    $text = Read-TextFile $Path
    if ($text -notmatch [regex]::Escape($BlockStart)) { return }
    $clean = Remove-Block $text
    Write-TextFile $Path ($(if ($clean) { "$clean`n" } else { '' })) -Lf:$Lf
    Write-Ok "removed Shoji block from $Path"
}

function Invoke-Uninstall {
    $ErrorActionPreference = 'Continue'
    Write-Title 'Uninstalling Shoji'
    Write-Info 'This removes Shoji''s config and restores the files it replaced. Installed programs stay.'
    Write-Info 'Windows Terminal settings go back to the copy saved on the first run, so later changes made in Settings are lost (a backup is kept).'
    if (-not (Confirm-Step 'Continue?')) { return }

    Remove-BlockFromFile (Join-Path $Docs 'PowerShell\Microsoft.PowerShell_profile.ps1')
    Remove-BlockFromFile (Join-Path $Docs 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1')
    Remove-BlockFromFile (Join-Path $HOME '.bashrc') -Lf
    Remove-BlockFromFile (Join-Path $HOME '.bash_profile') -Lf
    $lua = Join-Path $env:LOCALAPPDATA 'clink\starship.lua'
    if ((Test-Path $lua) -and ((Read-TextFile $lua) -match 'Shoji')) { Backup-File $lua; Remove-Item $lua -Force; Write-Ok "removed $lua" }
    Restore-Original (Join-Path $HOME '.config\starship.toml')
    foreach ($wt in Get-WtSettingsPaths) { Restore-Original $wt }

    if (Test-Cmd 'git') {
        $all = [ordered]@{}; foreach ($k in $GitSettings.Keys) { $all[$k] = $GitSettings[$k] }
        foreach ($k in @($all.Keys) + 'delta.light') {
            $v = & git config --global --get $k 2>&1 | Where-Object { $_ -is [string] }
            if ($v -and ($k -eq 'delta.light' -or $v -eq $all[$k])) { & git config --global --unset $k }
        }
        Write-Ok 'removed Shoji''s git settings'
    }

    if ((Test-Cmd 'wsl') -and -not ($Skip -contains 'wsl')) {
        $probe = Invoke-Wsl @('-e', 'sh', '-c', 'test -f ~/.zshrc && grep -q ">>> shoji >>>" ~/.zshrc && echo HAS')
        if ($probe.Out -match 'HAS') {
            New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
            $workWsl = Convert-ToWslPath $WorkDir
            $null = Invoke-Wsl @('-e', 'sh', '-c', "cp ~/.zshrc ~/.zshrc.shoji-uninstall-$Stamp.bak && cp ~/.zshrc '$workWsl/zshrc.current'")
            $clean = Remove-Block (Read-TextFile (Join-Path $WorkDir 'zshrc.current'))
            [IO.File]::WriteAllText((Join-Path $WorkDir 'zshrc.new'), ($(if ($clean) { "$clean`n" } else { '' })), (New-Object Text.UTF8Encoding $false))
            $null = Invoke-Wsl @('-e', 'sh', '-c', "cp '$workWsl/zshrc.new' ~/.zshrc")
            Write-Ok 'removed Shoji block from ~/.zshrc in WSL'
            Write-Info 'zsh is still your WSL shell. To go back to bash: wsl -u root chsh -s /bin/bash <your user>'
        }
    }

    if (Test-Path $StateFile) {
        $state = Get-Content $StateFile -Raw | ConvertFrom-Json
        $pkgs = @(Get-Prop $state 'installedPackages')
        if ($pkgs.Count -gt 0) {
            Write-Info 'Programs Shoji installed (remove any you don''t want):'
            foreach ($id in $pkgs) { Write-Info "  winget uninstall --id $id -e" }
        }
        Remove-Item $StateFile -Force
    }
    Write-Host ''
    Write-Host 'Shoji is uninstalled. Backups are in' $ShojiHome -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
function Show-Banner {
    Write-Host ''
    Write-Host '   ___ _               _ _ ' -ForegroundColor Cyan
    Write-Host '  / __| |_  ___  _ __ (_|_)' -ForegroundColor Cyan
    Write-Host '  \__ \ '' \/ _ \| ''_ \| | |' -ForegroundColor Cyan
    Write-Host '  |___/_||_\___/| .__/| |_|' -ForegroundColor Cyan
    Write-Host '                |_|  |__/  ' -ForegroundColor Cyan
    Write-Host "  terminal rice for Windows  v$ShojiVersion" -ForegroundColor DarkGray
}

if ($ListThemes) { Show-Themes; return }

Show-Banner

if ($Uninstall) { Invoke-Uninstall; return }

if (-not $env:LOCALAPPDATA -or [Environment]::OSVersion.Platform -ne 'Win32NT') {
    throw 'Shoji runs on Windows only.'
}

# Theme
$themeId = $null
if ($Theme) {
    $themeId = Resolve-Theme $Theme
    if (-not $themeId) { throw "Unknown theme '$Theme'. Run with -ListThemes to see them." }
}
elseif ($Yes) { $themeId = 'kanagawa' }
else {
    Write-Title 'Pick a theme'
    Show-Themes
    while (-not $themeId) {
        $answer = Read-Host '   Theme number or name (Enter for Kanagawa, "random" to roll)'
        if ([string]::IsNullOrWhiteSpace($answer)) { $themeId = 'kanagawa' } else { $themeId = Resolve-Theme $answer.Trim() }
        if (-not $themeId) { Write-Host '   Not a theme on the list.' -ForegroundColor Yellow }
    }
}
$palette = Get-Palette $themeId

# Prompt style
if (-not $Prompt) {
    if ($Yes) { $Prompt = 'minimal' }
    else {
        Write-Title 'Pick a prompt style'
        Write-Info '1. minimal    ~/projects/site on main [!1] took 2s    (arrow on the next line)'
        Write-Info '2. powerline  colored segments for folder, git and languages'
        Write-Info '3. lean       ~/site main !1 >  (one short line)'
        $answer = Read-Host '   1, 2 or 3 (Enter for minimal)'
        $Prompt = switch ($answer.Trim()) { '2' { 'powerline' } '3' { 'lean' } 'powerline' { 'powerline' } 'lean' { 'lean' } default { 'minimal' } }
    }
}

Write-Title 'Plan'
Write-Info "theme   $($palette.Name) ($($palette.Variant))"
Write-Info "prompt  $Prompt"
$parts = @('tools', 'font', 'terminal', 'pwsh', 'winps', 'gitbash', 'cmd', 'git', 'wsl') | Where-Object { Use-Part $_ }
Write-Info "parts   $($parts -join ', ')"
if ($Skip.Count) { Write-Info "skipped $($Skip -join ', ')" }
if ($DryRun) { Write-Info "dry run: nothing changes; previews go to $PreviewDir" }
Write-Info 'Shells that are already open keep running untouched; new tabs pick up the changes.'
if (-not (Confirm-Step 'Go ahead?')) { Write-Host '   Nothing changed.'; return }

if ($DryRun) { New-Item -ItemType Directory -Force -Path $PreviewDir | Out-Null }
# Pick up tools installed since this shell started.
Update-SessionPath

if (Use-Part 'tools') { Install-Tools }
$fontFace = if (Use-Part 'font') { Install-Font } else { Get-NerdFontFace }
$starshipPath = Set-Starship $palette $Prompt
if (Use-Part 'pwsh') { Set-PowerShell7 $palette }
if (Use-Part 'winps') { Set-WindowsPowerShell $palette }
if (Use-Part 'gitbash') { Set-GitBash $palette }
if (Use-Part 'cmd') { Set-Cmd }
if (Use-Part 'git') { Set-Git $palette }
if (Use-Part 'terminal') { Set-WindowsTerminal $palette $fontFace }
if (Use-Part 'wsl') { Set-Wsl $palette $starshipPath }
Save-State $palette $Prompt

Write-Host ''
if ($DryRun) {
    Write-Host "Dry run finished. Preview files: $PreviewDir" -ForegroundColor Magenta
}
else {
    Write-Host "Done. Open a new Windows Terminal tab (Ctrl+Shift+T) to see $($palette.Name)." -ForegroundColor Green
    Write-Host 'Try: z <folder>, Ctrl+R (history), Ctrl+T (files), ll, lt, lg (lazygit), y (yazi).' -ForegroundColor Gray
    Write-Host "Backups: $ShojiHome. Undo everything with: .\shoji.ps1 -Uninstall" -ForegroundColor Gray
}
if ($script:Notes.Count) {
    Write-Host ''
    Write-Host 'Things to look at:' -ForegroundColor Yellow
    foreach ($n in $script:Notes) { Write-Host "  - $n" -ForegroundColor Yellow }
}
