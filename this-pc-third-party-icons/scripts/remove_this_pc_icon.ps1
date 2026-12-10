<#
.SYNOPSIS
备份并移除 Windows「此电脑」中的第三方图标（按 CLSID GUID）。

.DESCRIPTION
1. 删除前把每个注册表项写成 .reg 备份文件（含原始键值），便于日后双击恢复。
2. 清理 HKLM / HKLM\WOW6432Node / HKCU / HKCU\WOW6432Node 四处的 NameSpace\{GUID}。
3. 默认不重启 Explorer；需要时加 -RestartExplorer。

用法：
  powershell -NoProfile -ExecutionPolicy Bypass -File remove_this_pc_icon.ps1 `
      -Guid '{679F137C-3162-45da-BE3C-2F9C3D093F64}' `
      -BackupDir 'C:\backup' [-BackupOnly] [-RestartExplorer]
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$Guid,

    [string]$BackupDir = (Get-Location).Path,

    [switch]$BackupOnly,

    [switch]$RestartExplorer
)

$ErrorActionPreference = 'Stop'

if ($Guid -notmatch '^\{[0-9a-fA-F\-]+\}$') {
    throw "GUID 格式不正确，应为形如 {679F137C-3162-45da-BE3C-2F9C3D093F64} 的形式。收到: $Guid"
}

$base = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace'
$locations = @(
    @{ RegPath = "Registry::HKEY_LOCAL_MACHINE\$base\$Guid";        RegText = "HKEY_LOCAL_MACHINE\$base\$Guid" },
    @{ RegPath = "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\$base\$Guid"; RegText = "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\$base\$Guid" },
    @{ RegPath = "Registry::HKEY_CURRENT_USER\$base\$Guid";         RegText = "HKEY_CURRENT_USER\$base\$Guid" }
)

# 解析显示名（用于备份文件注释）
$displayName = '(unknown)'
foreach ($clsidRoot in @('Registry::HKEY_CLASSES_ROOT\CLSID', 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID')) {
    $p = "$clsidRoot\$Guid"
    if (Test-Path -LiteralPath $p) {
        $k = Get-Item -LiteralPath $p -ErrorAction SilentlyContinue
        if ($null -ne $k -and $k.GetValue('')) { $displayName = $k.GetValue(''); break }
    }
}

$found = @()
foreach ($loc in $locations) {
    if (Test-Path -LiteralPath $loc.RegPath) { $found += $loc }
}

if ($found.Count -eq 0) {
    Write-Host "未找到该 GUID 的任何注册表项，无需操作: $Guid"
    exit 0
}

# ---- 生成 .reg 备份（纯文本写出，不依赖 reg.exe） ----
if (-not (Test-Path -LiteralPath $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
}
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$safeGuid = $Guid.Trim('{', '}') -replace '[^0-9a-zA-Z\-]', '_'
$backupFile = Join-Path $BackupDir ("restore_this_pc_icon_${safeGuid}_$stamp.reg")

$lines = @()
$lines += 'Windows Registry Editor Version 5.00'
$lines += ''
$lines += "; 图标名称: $displayName"
$lines += "; GUID: $Guid"
$lines += "; 备份时间: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
$lines += '; 想恢复时双击本文件导入，然后重启 Explorer'
$lines += ''

foreach ($loc in $found) {
    $lines += "[$($loc.RegText)]"
    $key = Get-Item -LiteralPath $loc.RegPath -ErrorAction SilentlyContinue
    if ($null -ne $key) {
        foreach ($valueName in $key.GetValueNames()) {
            $v = $key.GetValue($valueName)
            $kind = $key.GetValueKind($valueName)
            if ($kind -eq 'String' -or $kind -eq 'ExpandString') {
                $escaped = ([string]$v) -replace '\\', '\\' -replace '"', '\"'
                $namePart = if ($valueName -eq '') { '@' } else { "`"$valueName`"" }
                $lines += "$namePart=`"$escaped`""
            }
        }
    }
    $lines += ''
}

$utf8Bom = New-Object System.Text.UTF8Encoding $true
[System.IO.File]::WriteAllText($backupFile, ($lines -join "`r`n"), $utf8Bom)
Write-Host "已备份 -> $backupFile"
Write-Host "  命中 $($found.Count) 处注册表项"

if ($BackupOnly) {
    Write-Host '仅备份模式（未删除）。'
    exit 0
}

# ---- 删除 ----
foreach ($loc in $found) {
    try {
        Remove-Item -LiteralPath $loc.RegPath -Recurse -Force -ErrorAction Stop
        Write-Host "已删除: $($loc.RegText)"
    } catch {
        Write-Warning "删除失败: $($loc.RegText) -- $($_.Exception.Message)"
    }
}

# ---- 验证 ----
$remaining = 0
foreach ($loc in $locations) {
    if (Test-Path -LiteralPath $loc.RegPath) { $remaining++ }
}
if ($remaining -eq 0) {
    Write-Host '验证通过：该 GUID 的所有注册表项已清除。'
} else {
    Write-Warning "仍有 $remaining 处残留，请检查权限后重试。"
}

if ($RestartExplorer) {
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
        Start-Process explorer.exe
    }
    Write-Host 'Explorer 已重启。'
} else {
    Write-Host '未重启 Explorer。请运行 Stop-Process -Name explorer -Force 或注销/登录使改动生效。'
}

Write-Host ""
Write-Host "恢复方式：双击 $backupFile 导入，然后重启 Explorer。"
