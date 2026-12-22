[CmdletBinding()]
param(
    [string]$Repo = "jueda12/arke-xp-luna",
    [string]$TargetExe = "",
    [int]$IntervalHours = 3
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceSync = Join-Path $scriptDir "Sync-Arke-Luna.ps1"
if (-not (Test-Path -LiteralPath $sourceSync)) {
    throw "找不到 Sync-Arke-Luna.ps1：$sourceSync"
}

function Find-OfficialArke {
    $programFilesX86 = [Environment]::GetEnvironmentVariable("ProgramFiles(x86)")
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Arke\arke.exe"),
        (Join-Path $env:ProgramFiles "Arke\arke.exe")
    )
    if ($programFilesX86) { $candidates += (Join-Path $programFilesX86 "Arke\arke.exe") }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) { return [IO.Path]::GetFullPath($candidate) }
    }
    return $null
}
function Test-IsProtectedPath([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $roots = @($env:ProgramFiles, [Environment]::GetEnvironmentVariable("ProgramFiles(x86)"))
    foreach ($root in $roots) {
        if ($root) {
            $rootFull = [IO.Path]::GetFullPath($root).TrimEnd([IO.Path]::DirectorySeparatorChar)
            if ($full.Equals($rootFull, [StringComparison]::OrdinalIgnoreCase) -or
                $full.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
                return $true
            }
        }
    }
    return $false
}

if ([string]::IsNullOrWhiteSpace($TargetExe)) { $TargetExe = Find-OfficialArke }
if (-not $TargetExe -or -not (Test-Path -LiteralPath $TargetExe)) {
    throw "找不到官方 Arke 安裝版。請用 -TargetExe 指定 arke.exe。"
}
$TargetExe = [IO.Path]::GetFullPath($TargetExe)
$protected = Test-IsProtectedPath $TargetExe

$installDir = Join-Path $env:LOCALAPPDATA "Arke\luna-sync"
New-Item -ItemType Directory -Path $installDir -Force | Out-Null
$installedSync = Join-Path $installDir "Sync-Arke-Luna.ps1"
Copy-Item -LiteralPath $sourceSync -Destination $installedSync -Force

$taskName = "Arke XP Luna updater"
$powershell = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
$args = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$installedSync`" -Repo `"$Repo`" -TargetExe `"$TargetExe`""

$action = New-ScheduledTaskAction -Execute $powershell -Argument $args -WorkingDirectory $installDir
$tLogon = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$tRepeat = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Hours $IntervalHours)
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew
$runLevel = if ($protected) { "Highest" } else { "Limited" }
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel $runLevel

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger @($tLogon, $tRepeat) -Settings $settings -Principal $principal -Description "Sync prebuilt Arke XP Luna from GitHub Releases (no local Rust/MSVC build)" -Force | Out-Null
Write-Host "已更新排程工作：$taskName"
Write-Host "同步腳本：$installedSync"
Write-Host "檢查頻率：登入時及每 $IntervalHours 小時一次"
