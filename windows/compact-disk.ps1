# Shrinks Ubuntu's virtual disk (ext4.vhdx) so Windows gets back the space freed inside Ubuntu.
# Used by: dataden clean --compact. Uses diskpart, as Microsoft documents; needs administrator rights
# and stops WSL while it runs.
param([string]$Distro, [string]$VhdPath)
$ErrorActionPreference = 'Stop'

if (-not $VhdPath) {
    # Not elevated yet: find the disk now (an admin account can have a different registry), then elevate.
    $d = Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' |
        ForEach-Object { Get-ItemProperty $_.PSPath } |
        Where-Object { $_.DistributionName -eq $Distro } | Select-Object -First 1
    if (-not $d) { throw "WSL distribution '$Distro' not found." }
    $VhdPath = Join-Path ($d.BasePath -replace '^\\\\\?\\', '') 'ext4.vhdx'
    if (-not (Test-Path $VhdPath)) { throw "Virtual disk not found: $VhdPath" }
    Start-Process powershell.exe -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-VhdPath', "`"$VhdPath`"")
    return
}

$before = (Get-Item $VhdPath).Length
Write-Host 'Stopping WSL (Ubuntu windows close)...'
wsl.exe --shutdown
Start-Sleep -Seconds 3
$script = Join-Path $env:TEMP 'dataden-compact.txt'
"select vdisk file=`"$VhdPath`"`r`nattach vdisk readonly`r`ncompact vdisk`r`ndetach vdisk`r`n" |
    Set-Content $script -Encoding ascii
diskpart /s $script | Out-Host
Remove-Item $script -ErrorAction SilentlyContinue
$after = (Get-Item $VhdPath).Length
Write-Host ("`nUbuntu's disk: {0:N1} GB -> {1:N1} GB. You can open Ubuntu again." -f ($before / 1GB), ($after / 1GB))
Read-Host 'Press Enter to close'
