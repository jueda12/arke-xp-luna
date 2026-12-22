[CmdletBinding()]
param(
    [string]$Repo = "jueda12/arke-xp-luna",
    [string]$TargetExe = "",
    [switch]$Force
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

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

$logDir = Join-Path $env:LOCALAPPDATA "Arke"
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$logPath = Join-Path $logDir "luna-sync.log"

function Write-SyncLog([string]$Message) {
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Message"
    Add-Content -LiteralPath $logPath -Value $line -Encoding utf8
    try {
        $lines = Get-Content -LiteralPath $logPath -ErrorAction SilentlyContinue
        if ($lines.Count -gt 200) {
            $lines | Select-Object -Last 200 | Set-Content -LiteralPath $logPath -Encoding utf8
        }
    } catch {}
}

if ([string]::IsNullOrWhiteSpace($TargetExe)) { $TargetExe = Find-OfficialArke }
if (-not $TargetExe -or -not (Test-Path -LiteralPath $TargetExe)) {
    Write-SyncLog "ERROR: official arke.exe not found"
    throw "找不到官方 Arke 安裝版。請用 -TargetExe 指定 arke.exe。"
}
$TargetExe = [IO.Path]::GetFullPath($TargetExe)

$headers = @{ "User-Agent" = "arke-xp-luna-sync" }
$apiUrl = "https://api.github.com/repos/$Repo/releases/latest"
try {
    $release = Invoke-RestMethod -Uri $apiUrl -Headers $headers -TimeoutSec 30
} catch {
    $status = $null
    if ($_.Exception.Response -and $_.Exception.Response.StatusCode) {
        $status = [int]$_.Exception.Response.StatusCode
    }
    if ($status -eq 404) {
        Write-SyncLog "INFO: no published release yet in $Repo"
        exit 0
    }
    Write-SyncLog "ERROR: GitHub API failed ($($_.Exception.Message))"
    throw
}

$tag = [string]$release.tag_name
$exeAsset = $release.assets | Where-Object { $_.name -eq "arke.exe" } | Select-Object -First 1
$shaAsset = $release.assets | Where-Object { $_.name -eq "arke.exe.sha256" } | Select-Object -First 1
if (-not $exeAsset -or -not $shaAsset) {
    Write-SyncLog "WARN: release $tag missing arke.exe or arke.exe.sha256"
    exit 0
}

$shaText = (Invoke-WebRequest -Uri $shaAsset.browser_download_url -Headers $headers -UseBasicParsing -TimeoutSec 30).Content
$expectedSha = (($shaText -split '\s+')[0]).Trim().ToLowerInvariant()
if ($expectedSha -notmatch '^[0-9a-f]{64}$') {
    Write-SyncLog "ERROR: invalid sha256 in release $tag"
    throw "Release $tag 的 sha256 格式無效。"
}

$currentSha = (Get-FileHash -Algorithm SHA256 -LiteralPath $TargetExe).Hash.ToLowerInvariant()
if (-not $Force -and $currentSha -eq $expectedSha) {
    Write-SyncLog "OK: already up-to-date ($tag)"
    exit 0
}

$running = Get-Process -Name "arke" -ErrorAction SilentlyContinue
if ($running) {
    Write-SyncLog "DEFER: update available ($tag) but arke.exe is running; will retry next cycle"
    exit 0
}

$tmpExe = Join-Path $env:TEMP "arke-luna-sync-$PID.tmp.exe"
try {
    Write-SyncLog "DOWNLOAD: fetching $tag from $Repo"
    Invoke-WebRequest -Uri $exeAsset.browser_download_url -Headers $headers -OutFile $tmpExe -UseBasicParsing -TimeoutSec 300
    $actualSha = (Get-FileHash -Algorithm SHA256 -LiteralPath $tmpExe).Hash.ToLowerInvariant()
    if ($actualSha -ne $expectedSha) {
        throw "SHA256 驗證失敗 (expected=$expectedSha actual=$actualSha)"
    }
    Move-Item -LiteralPath $tmpExe -Destination $TargetExe -Force
    Write-SyncLog "UPDATED: replaced $TargetExe with $tag ($actualSha)"
    Write-Host "已更新為 Arke XP Luna ($tag)：$TargetExe"
} finally {
    if (Test-Path -LiteralPath $tmpExe) {
        Remove-Item -LiteralPath $tmpExe -Force -ErrorAction SilentlyContinue
    }
}
