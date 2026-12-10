# Helpers to set the terminal font in Windows Terminal and VS Code settings.
# Rules: never override a font the user already chose, keep a backup before writing,
# and give up (return 'manual') if the file can't be parsed safely.
# Works in Windows PowerShell 5.1 (what `dataden windows` runs) and PowerShell 7.

function Read-JsonLoose([string]$Path) {
    $raw = [IO.File]::ReadAllText($Path)
    $clean = [regex]::Replace($raw, '(?m)^\s*//.*$', '')        # whole-line // comments
    $clean = [regex]::Replace($clean, ',(\s*[}\]])', '$1')     # trailing commas
    return ($clean | ConvertFrom-Json)
}

function Write-JsonWithBackup([string]$Path, $Object) {
    if (Test-Path $Path) {
        Copy-Item $Path ("$Path.dataden-backup-" + (Get-Date -Format 'yyyyMMddHHmmss')) -Force
    }
    $json = $Object | ConvertTo-Json -Depth 64
    [IO.File]::WriteAllText($Path, $json, (New-Object System.Text.UTF8Encoding $false))
}

function Get-Prop($Object, [string]$Name) {
    $p = $Object.PSObject.Properties[$Name]
    if ($p) { return ,$p.Value } else { return $null }   # "," stops PowerShell unwrapping 1-item arrays
}

# Returns 'set', 'kept' (user already has a font) or 'manual' (couldn't edit safely).
function Set-WindowsTerminalFont([string]$Path, [string]$Face) {
    try { $s = Read-JsonLoose $Path } catch { return 'manual' }
    $profiles = Get-Prop $s 'profiles'
    if ($null -eq $profiles -or $profiles -is [array]) { return 'manual' }   # old settings format
    $defaults = Get-Prop $profiles 'defaults'
    if ($null -eq $defaults) {
        $defaults = [pscustomobject]@{}
        $profiles | Add-Member -NotePropertyName defaults -NotePropertyValue $defaults
    }
    $font = Get-Prop $defaults 'font'
    if ($font -and (Get-Prop $font 'face')) { return 'kept' }
    if ((Get-Prop $defaults 'fontFace')) { return 'kept' }                    # legacy key
    if ($null -eq $font) {
        $font = [pscustomobject]@{}
        $defaults | Add-Member -NotePropertyName font -NotePropertyValue $font
    }
    $font | Add-Member -NotePropertyName face -NotePropertyValue $Face -Force
    Write-JsonWithBackup $Path $s
    return 'set'
}

function Set-VSCodeTerminalFont([string]$Path, [string]$Face) {
    $key = 'terminal.integrated.fontFamily'
    if (-not (Test-Path $Path)) {
        New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
        Write-JsonWithBackup $Path ([pscustomobject]@{ $key = $Face })
        return 'set'
    }
    try { $s = Read-JsonLoose $Path } catch { return 'manual' }
    if ($null -eq $s) { $s = [pscustomobject]@{} }                          # empty file
    if (Get-Prop $s $key) { return 'kept' }
    $s | Add-Member -NotePropertyName $key -NotePropertyValue $Face -Force
    Write-JsonWithBackup $Path $s
    return 'set'
}

# All Windows Terminal settings files present (Store, Preview, unpackaged installs).
function Get-WindowsTerminalSettingsPaths {
    @(
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
        "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
    ) | Where-Object { Test-Path $_ }
}
