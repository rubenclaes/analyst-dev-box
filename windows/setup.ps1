# analyst-dev-box: Windows-side setup. Run from Ubuntu with:  devbox windows
# Installs (per user, no admin needed): VS Code if missing, the VS Code WSL extension,
# JetBrainsMono Nerd Font (icons in prompt and `ls`), and a default %USERPROFILE%\.wslconfig if you have none.
# Safe to re-run.
param(
    [switch]$SkipVSCode,
    [switch]$SkipFont,
    [switch]$SkipWslConfig
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # makes Invoke-WebRequest much faster

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Ok($msg)   { Write-Host "    + $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "    ! $msg" -ForegroundColor Yellow }

$FontFamily = 'JetBrainsMono Nerd Font'

# --- VS Code + WSL extension -------------------------------------------------------
if (-not $SkipVSCode) {
    Step 'VS Code'
    $code = Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code\bin\code.cmd'
    if (-not (Test-Path $code)) {
        $found = Get-Command code.cmd -ErrorAction SilentlyContinue
        if ($found) { $code = $found.Source }
    }
    if (-not (Test-Path $code)) {
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            Write-Host '    Installing VS Code with winget...'
            winget install --id Microsoft.VisualStudioCode --exact --scope user --silent `
                --accept-source-agreements --accept-package-agreements | Out-Null
        } else {
            Warn 'winget not available: install VS Code from https://code.visualstudio.com and re-run.'
        }
    }
    if (Test-Path $code) {
        & $code --install-extension ms-vscode-remote.remote-wsl --force | Out-Null
        Ok 'VS Code + WSL extension'
    }
}

# --- Nerd Font ------------------------------------------------------------------
if (-not $SkipFont) {
    Step $FontFamily
    $fontDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
    $already = @(Get-ChildItem $fontDir -Filter 'JetBrainsMonoNerdFont-*.ttf' -ErrorAction SilentlyContinue)
    if ($already.Count -gt 0) {
        Ok 'already installed'
    } else {
        $zip = Join-Path $env:TEMP 'JetBrainsMono-NerdFont.zip'
        $dir = Join-Path $env:TEMP 'JetBrainsMono-NerdFont'
        Invoke-WebRequest -Uri 'https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip' -OutFile $zip
        Expand-Archive -Path $zip -DestinationPath $dir -Force
        $files = @(Get-ChildItem $dir -Filter 'JetBrainsMonoNerdFont-*.ttf')
        if ($files.Count -eq 0) { throw 'No JetBrainsMonoNerdFont-*.ttf files in the download.' }
        New-Item -ItemType Directory -Force -Path $fontDir | Out-Null
        $reg = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
        foreach ($f in $files) {
            $target = Join-Path $fontDir $f.Name
            Copy-Item $f.FullName $target -Force
            New-ItemProperty -Path $reg -Name "$($f.BaseName) (TrueType)" -Value $target -PropertyType String -Force | Out-Null
        }
        Remove-Item $zip, $dir -Recurse -Force -ErrorAction SilentlyContinue
        Ok "installed $($files.Count) font files (for your user)"
    }
}

# --- .wslconfig -------------------------------------------------------------------
if (-not $SkipWslConfig) {
    Step '.wslconfig'
    $wslconfig = Join-Path $env:USERPROFILE '.wslconfig'
    if (Test-Path $wslconfig) {
        Ok "kept your existing $wslconfig"
    } else {
        Copy-Item (Join-Path $PSScriptRoot 'wslconfig.example') $wslconfig
        Ok "created $wslconfig (applies after: wsl --shutdown)"
    }
}

# --- Manual steps -------------------------------------------------------------------
Step 'Two clicks left (one time)'
Write-Host @"
    1. Windows Terminal: Settings > Ubuntu-24.04 > Appearance > Font face > "$FontFamily"
    2. VS Code: Ctrl+, > search "terminal font" > Terminal > Integrated: Font Family > $FontFamily
    Then close and reopen Windows Terminal and VS Code.
"@
