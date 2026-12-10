<#
.SYNOPSIS
只读枚举 Windows「此电脑」(My Computer) 中显示的命名空间图标。

.DESCRIPTION
遍历 HKLM / HKLM\WOW6432Node / HKCU 下的 Explorer\MyComputer\NameSpace，
解析每个 CLSID 的显示名，标注是否为 Windows 内置项，并统计它注册在哪几个 hive。
本脚本不做任何修改，可安全反复运行。

用法：
  powershell -NoProfile -ExecutionPolicy Bypass -File list_this_pc_icons.ps1
#>

$ErrorActionPreference = 'Stop'

# Windows 内置项（下载/文档/图片/音乐/视频/桌面等），不要删除这些
$builtinGuids = @(
    '{088e3905-0323-4b02-9826-5d99428e115f}',
    '{1CF1260C-4DD0-4ebb-811F-33C572699FDE}',
    '{24ad3ad4-a569-4530-98e1-ab02f9417aa8}',
    '{374DE290-123F-4565-9164-39C4925E467B}',
    '{3ADD1653-EB32-4cb0-BBD7-DFA0ABB5ACCA}',
    '{3dfdf296-dbec-4fb4-81d1-6a3438bcf4de}',
    '{A0953C92-50DC-43bf-BE83-3742FED03C9C}',
    '{A8CDFF1C-4878-43be-B5FD-F8091C1C60D0}',
    '{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}',
    '{d3162b92-9365-467a-956b-92703aca08af}',
    '{f86fa3ab-70d2-4fc7-9c99-fcbf05467f3a}'
)

$roots = @(
    @{ Hive = 'HKLM';   Path = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace' },
    @{ Hive = 'HKLM64'; Path = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace' },
    @{ Hive = 'HKCU';   Path = 'Registry::HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace' }
)

function Get-ClsidDisplayName {
    param([string]$Guid)
    $candidates = @(
        "Registry::HKEY_CLASSES_ROOT\CLSID\$Guid",
        "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID\$Guid"
    )
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) {
            $key = Get-Item -LiteralPath $p -ErrorAction SilentlyContinue
            if ($null -ne $key) {
                $name = $key.GetValue('')
                if ($name) { return $name }
                # 系统内置项常用 LocalizedString（无默认值），原样返回便于区分
                $loc = $key.GetValue('LocalizedString')
                if ($loc) { return "内置资源: $loc" }
            }
        }
    }
    return '(未解析到名称)'
}

# GUID -> { Name, Hives }
$map = @{}
foreach ($r in $roots) {
    if (-not (Test-Path -LiteralPath $r.Path)) { continue }
    Get-ChildItem -LiteralPath $r.Path -ErrorAction SilentlyContinue | Where-Object {
        $_.PSChildName -match '^\{[0-9a-fA-F\-]+\}$'
    } | ForEach-Object {
        $guid = $_.PSChildName
        if (-not $map.ContainsKey($guid)) {
            $map[$guid] = [pscustomobject]@{
                Guid     = $guid
                Name     = Get-ClsidDisplayName -Guid $guid
                Hives    = @()
                System   = ($builtinGuids -contains $guid)
            }
        }
        $map[$guid].Hives += $r.Hive
    }
}

if ($map.Count -eq 0) {
    Write-Host '未在注册表中找到任何 NameSpace 图标项。'
    exit 0
}

$results = @()
foreach ($g in ($map.Keys | Sort-Object)) {
    $item = $map[$g]
    $results += [pscustomobject]@{
        GUID      = $item.Guid
        Name      = $item.Name
        'System?' = if ($item.System) { 'YES (勿删)' } else { 'no' }
        Hives     = ($item.Hives -join ',')
    }
}

$results | Format-Table -AutoSize
Write-Host ""
Write-Host "共 $($results.Count) 项。仅删除 System?=no 且用户确认的项；删除时须清掉 Hives 中列出的所有位置。"
