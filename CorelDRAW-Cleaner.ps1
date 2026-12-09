<#
.SYNOPSIS
    CorelDRAW 安装与卸载清理工具 (CorelDRAW Cleaner)
.DESCRIPTION
    基于 Corel 官方 KB (128900 / 131018 / 128017 / 128806 等) 整理的残留位置，
    提供：产品检测 -> 注册表备份 -> 按正确顺序卸载 -> 残留文件与注册表深度清理。
    支持 X3(13.0) 到 2026(27.0) 的全系列版本。

    安全设计：
      * 默认「标准模式」只清理与所选版本匹配的残留，避免影响其它 Corel 产品。
      * 「彻底模式 (-Aggressive)」会删除所有 Corel 注册表根键与文件夹，可能影响仍在使用
        的 CorelCAD / Paint Shop Pro /会声会影 等其它 Corel 产品，请谨慎使用。
      * 任何删除操作前都会备份相关注册表；支持 -DryRun 预演，不实际改动系统。

.PARAMETER Mode
    Menu(默认交互菜单) | Scan | Backup | Uninstall | Clean | Full | PreInstall | DeepScan(全盘 Corel 文件) | VCRedist(VC++ 排错模式，非常规卸载步骤)
.PARAMETER Version
    all(默认) 或版本号/年份，如 24.0 / 2022 / X8 / 27.0
.PARAMETER Aggressive
    彻底模式：忽略版本过滤，删除全部 Corel 残留（影响其它 Corel 产品）
.PARAMETER DryRun
    预演模式：只显示将执行的操作，不真正删除
.PARAMETER AutoConfirm
    跳过所有交互确认（用于无人值守）
.PARAMETER BackupPath
    自定义注册表备份输出目录
.PARAMETER SkipBackup
    跳过自动备份（不推荐）

.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1
    打开交互菜单

.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1 -Mode Full -Version 2022
    一键清理 CorelDRAW 2022（扫描+备份+卸载+清理）

.EXAMPLE
    .\CorelDRAW-Cleaner.ps1 -Mode Full -Version 2022 -DryRun
    预演清理 2022，不做实际改动

.NOTES
    作者  : WOSAI STUDIO@穿山阅海
    仓库  : https://github.com/xujianjian2004/CorelDRAW-Cleaner
    反馈  : 仓库 Issues，或 QQ 群「穿山阅海 AI 交流群」981188085
    许可证: MIT License (Copyright (c) 2026 WOSAI STUDIO)
    说明  : 脚本内的 $script:ToolVersion 必须与打包版本一致，构建脚本会校验。
#>

#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Scan', 'Backup', 'Uninstall', 'Clean', 'Full', 'PreInstall', 'DeepScan', 'VCRedist')]
    [string]$Mode = 'Menu',
    [string]$Version = 'all',
    [switch]$Aggressive,
    [switch]$DryRun,
    [switch]$AutoConfirm,
    [string]$BackupPath,
    [switch]$SkipBackup,
    [switch]$DeepScan
)

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

# ============ 作者与版本信息 ============
# ToolVersion 需与 GitHub Release 的 tag 一致；build\Build-Release.ps1 会校验，不一致直接构建失败。
$script:ToolVersion = '1.2.1'
$script:Author      = 'WOSAI STUDIO@穿山阅海'
$script:RepoUrl     = 'https://github.com/xujianjian2004/CorelDRAW-Cleaner'
$script:LicenseName = 'MIT License'

# ============ 版本映射表 ============
# N = 注册表内部版本号, Y = 市场年份/代号, T = 可用于匹配的字符串 token
$VERSION_INFO = @(
    @{ N = '13.0'; Y = 'X3';   T = @('13.0', 'X3') },
    @{ N = '14.0'; Y = 'X4';   T = @('14.0', 'X4') },
    @{ N = '15.0'; Y = 'X5';   T = @('15.0', 'X5') },
    @{ N = '16.0'; Y = 'X6';   T = @('16.0', 'X6') },
    @{ N = '17.0'; Y = 'X7';   T = @('17.0', 'X7') },
    @{ N = '18.0'; Y = 'X8';   T = @('18.0', 'X8') },
    @{ N = '19.0'; Y = '2017'; T = @('19.0', '2017') },
    @{ N = '20.0'; Y = '2018'; T = @('20.0', '2018') },
    @{ N = '21.0'; Y = '2019'; T = @('21.0', '2019') },
    @{ N = '22.0'; Y = '2020'; T = @('22.0', '2020') },
    @{ N = '23.0'; Y = '2021'; T = @('23.0', '2021') },
    @{ N = '24.0'; Y = '2022'; T = @('24.0', '2022') },
    @{ N = '24.3'; Y = '2023'; T = @('24.3', '2023', '24.0') },
    @{ N = '25.0'; Y = '2024'; T = @('25.0', '2024') },
    @{ N = '26.0'; Y = '2025'; T = @('26.0', '2025') },
    @{ N = '27.0'; Y = '2026'; T = @('27.0', '2026') }
)

# ============ 全局状态 ============
$script:VersionFilter = $Version
$script:VersionTokens = @()
$script:VersionChoices = @()     # 已安装版本列表（交互菜单用）
$script:VersionPrompted = $false # 交互菜单是否已询问过目标版本
$script:Aggressive = [bool]$Aggressive
$script:DryRun = [bool]$DryRun
$script:AutoConfirm = [bool]$AutoConfirm
$script:SkipBackup = [bool]$SkipBackup
$script:DeepScan = [bool]$DeepScan

# 用于「重启后删除」被占用文件的原生 API (MoveFileEx: MOVEFILE_DELAY_UNTIL_REBOOT)
$script:PendingDeleteSupported = $false
try {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CorelCleanerNative {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool MoveFileEx(string lpExistingFileName, string lpNewFileName, int dwFlags);
}
'@
    $script:PendingDeleteSupported = $true
} catch { }
# 运行目录：脚本直接运行时用 $PSScriptRoot；被 PS2EXE 编译成 exe 后 $PSScriptRoot 为空，
# 退回 exe 自身路径（$ScriptRoot 由 PS2EXE 注入）；两者都拿不到时用当前目录。
$script:RootDir = if ($PSScriptRoot) {
    $PSScriptRoot
} elseif ($MyInvocation.MyCommand.Path) {
    Split-Path -Parent $MyInvocation.MyCommand.Path
} elseif (Get-Variable -Name ScriptRoot -Scope Script -ErrorAction SilentlyContinue) {
    $script:ScriptRoot
} else {
    (Get-Location).Path
}
$script:LogPath = Join-Path $script:RootDir ("CorelDRAW-Cleaner-{0:yyyyMMdd}.log" -f (Get-Date))
$script:BackupRoot = if ($BackupPath) { $BackupPath } else { Join-Path $script:RootDir 'Backup' }

# 根据版本过滤构造匹配 token 集合
function Get-VersionTokens {
    param([string]$v)
    if ($v -eq 'all') {
        # "all" 表示所有版本：只匹配已知的版本标识，而不是匹配任意字符串，
        # 这样标准模式不会误删 CUH / PCU / Setup 等共享注册表项。
        $all = @()
        foreach ($r in $VERSION_INFO) { $all += $r.T }
        return @($all | Select-Object -Unique)
    }
    foreach ($r in $VERSION_INFO) {
        if ($v -eq $r.N -or $v -eq $r.Y -or $r.T -contains $v) {
            return @($v) + $r.T | Select-Object -Unique
        }
    }
    return @($v)
}
# 取主版本号（如 24.0 -> "24"、27.0 -> "27"），用于匹配安装目录下的 "\27\" 这种短版本文件夹
function Get-VersionMajor {
    param([string]$v)
    if ($v -eq 'all') { return $null }
    foreach ($r in $VERSION_INFO) {
        if ($v -eq $r.N -or $v -eq $r.Y -or $r.T -contains $v) {
            return ($r.N -split '\.')[0]
        }
    }
    return $null
}
$script:VersionTokens = @(Get-VersionTokens $Version)
$script:VersionMajor = Get-VersionMajor $Version

# ============ 基础输出 / 日志 ============
function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    # 首次写日志时先落一个带署名的文件头，方便用户把日志发到群里排查
    if (-not $script:LogHeaderWritten -and $script:LogPath) {
        $script:LogHeaderWritten = $true
        $header = @(
            ('=' * 70),
            ("  CorelDRAW 安装与卸载清理工具 v{0}" -f $script:ToolVersion),
            ("  作者: {0}" -f $script:Author),
            ("  仓库: {0}" -f $script:RepoUrl),
            ("  许可证: {0}" -f $script:LicenseName),
            ('=' * 70)
        ) -join "`r`n"
        Add-Content -LiteralPath $script:LogPath -Value $header -Encoding UTF8 -ErrorAction SilentlyContinue
    }
    $line = '[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}
function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host ('=' * 70) -ForegroundColor DarkCyan
    Write-Host ("  $Title") -ForegroundColor Cyan
    Write-Host ('=' * 70) -ForegroundColor DarkCyan
    Write-Log "==== $Title ===="
}
function Write-Info { param([string]$m) Write-Host "[信息] $m" -ForegroundColor Gray; Write-Log $m }
function Write-Ok   { param([string]$m) Write-Host "[完成] $m" -ForegroundColor Green; Write-Log $m 'OK' }
function Write-Warn { param([string]$m) Write-Host "[警告] $m" -ForegroundColor Yellow; Write-Log $m 'WARN' }
function Write-Err  { param([string]$m) Write-Host "[错误] $m" -ForegroundColor Red; Write-Log $m 'ERROR' }
function Write-Action { param([string]$m)
    if ($script:DryRun) { Write-Host "[预演] $m" -ForegroundColor Magenta; Write-Log "DRYRUN: $m" 'DRYRUN' }
    else { Write-Host "[操作] $m" -ForegroundColor White; Write-Log "ACTION: $m" }
}
function Confirm-Action {
    param([string]$Message)
    if ($script:AutoConfirm -or $script:DryRun) { return $true }
    Write-Host ''
    Write-Host "$Message" -ForegroundColor Yellow
    $answer = Read-Host '请输入 Y 确认，其它任意键取消'
    return ($answer -match '^[Yy]')
}

function Test-IsAdmin {
    $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object System.Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-TokenMatch {
    param([string]$Text, [string[]]$Tokens)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    foreach ($t in $Tokens) {
        # 短代号 X3~X8 必须用单词边界，否则 "X6" 会误匹配 "x64"、"X8" 会误匹配 "x86"
        if ($t -match '^X\d$') { $pattern = '(?i)\b' + $t + '\b' }
        elseif ($t -match '^\d{4}$') { $pattern = '(?i)(?<!\d)' + $t + '(?!\d)' }
        else { $pattern = [regex]::Escape($t) }
        if ($Text -match $pattern) { return $true }
    }
    return $false
}
function Test-VersionMatch {
    param([string]$Text)
    return (Test-TokenMatch $Text $script:VersionTokens)
}

# 文件夹/注册表子项匹配：常规版本 token，或精确命中主版本号（如目录名 "27"）
function Test-VersionFolderMatch {
    param([string]$Name)
    if (Test-VersionMatch $Name) { return $true }
    if ($script:VersionMajor -and $Name -eq $script:VersionMajor) { return $true }
    return $false
}

# 与具体版本无关、但属于 CorelDRAW 安装足迹的公共组件
function Test-CorelComponentAlways {
    param([string]$Name)
    return ($Name -match 'Windows Shell Extension|Ghostscript|Corel Update Manager|Visual Studio Tools for Applications')
}

# 用于文件夹/注册表名称的匹配：版本 token 命中，或在 all/彻底模式下命中产品主名称
function Test-VersionPathMatch {
    param([string]$Name)
    if (Test-VersionMatch $Name) { return $true }
    if (($script:VersionFilter -eq 'all' -or $script:Aggressive) -and $Name -match 'CorelDRAW|Corel DESIGNER|Photo-Paint') { return $true }
    return $false
}

# ============ 检测函数 ============
function Get-UninstallPriority {
    param([string]$n)
    if ($n -match 'Windows Shell Extension') { return 1 }
    if ($n -match 'Ghostscript') { return 2 }
    if ($n -match 'Corel|Photo-Paint|Ulead|XVL|Visual Studio Tools for Applications') { return 3 }
    return 4
}

function Get-CorelInstalledProducts {
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    $result = @()
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue | ForEach-Object {
            $key = $_
            $name = $key.GetValue('DisplayName')
            if (-not $name) { return }
            if ($name -notmatch 'Corel|Ghostscript|Photo-Paint|Ulead|XVL|Visual Studio Tools for Applications') { return }
            $guid = $key.PSChildName
            $ver = $key.GetValue('DisplayVersion')
            # 主产品必须名称中含 Corel/Photo-Paint 等关键标识且版本 token 命中，
            # 避免 "2022" 误匹配到其它厂商的 "Visual Studio Tools for Applications 2022"。
            $matched = $false
            if ($name -match 'CorelDRAW|Corel |Photo-Paint|Ulead|XVL') {
                $matched = Test-VersionMatch "$name $ver"
            }
            # 公共组件（Shell 扩展 / Ghostscript / 更新管理器 / VSTA）：
            # 仅在 all 或彻底模式下处理，避免针对单个版本时误删其它版本依赖的组件。
            if (-not $matched -and ($script:VersionFilter -eq 'all' -or $script:Aggressive) -and (Test-CorelComponentAlways $name)) {
                $matched = $true
            }
            $result += [pscustomobject]@{
                Type        = '产品'
                Name        = $name
                Version     = $ver
                Guid        = $guid
                Uninstall       = $key.GetValue('UninstallString')
                Quiet           = $key.GetValue('QuietUninstallString')
                InstallLocation = $key.GetValue('InstallLocation')
                DisplayIcon     = $key.GetValue('DisplayIcon')
                RegistryKey     = $key.PSPath
                Priority    = Get-UninstallPriority $name
                AggressiveOnly = $false
                Matched     = $matched
            }
        }
    }
    # 去重：注册表里可能同时存在 {GUID} 和 _{GUID} 两个条目指向同一产品，
    # 保留不带下划线的那一个，避免重复卸载。
    $result = @($result | Group-Object { $_.Guid -replace '^_', '' } | ForEach-Object {
        ($_.Group | Sort-Object { $_.Guid.StartsWith('_') } | Select-Object -First 1)
    })
    return @($result | Sort-Object Priority, Name)
}

# ---------- 已安装版本枚举 / 交互选择 ----------
# 按 VERSION_INFO 逐行匹配当前机器上真实存在的版本，供交互菜单选择"只卸某一个版本"
function Get-InstalledVersionChoices {
    $products = @(Get-CorelInstalledProducts)
    $choices = @()
    foreach ($r in $VERSION_INFO) {
        $hits = @($products | Where-Object {
            $_.Name -match 'CorelDRAW|Photo-Paint|Corel DESIGNER' -and
            (Test-TokenMatch ("{0} {1}" -f $_.Name, $_.Version) $r.T)
        })
        if ($hits.Count -gt 0) {
            $choices += [pscustomobject]@{
                Filter = $r.N
                Label  = ('CorelDRAW {0}' -f $r.Y)
                Detail = ('内部版本 {0}' -f $r.N)
                Count  = $hits.Count
            }
        }
    }
    return @($choices | Sort-Object { [double]$_.Filter } -Descending)
}

# 切换目标版本后必须同步刷新 token 集合与主版本号，否则后续扫描仍按旧过滤条件
function Set-TargetVersion {
    param([string]$Filter)
    $script:VersionFilter = $Filter
    $script:VersionTokens = @(Get-VersionTokens $Filter)
    $script:VersionMajor  = Get-VersionMajor $Filter
    if ($Filter -eq 'all') {
        Write-Info '目标版本: 全部版本（含 Shell 扩展 / 更新管理器等共享组件）'
    } else {
        Write-Info ("目标版本: {0}（其它版本不会被卸载或清理）" -f $Filter)
    }
}

# 仅在检测到多个版本时才询问；单版本机器保持 'all'，以免漏掉共享组件
function Select-TargetVersion {
    param($Choices = $null)
    if ($null -eq $Choices) { $Choices = @(Get-InstalledVersionChoices) }
    $script:VersionChoices = @($Choices)
    if ($script:VersionChoices.Count -le 1) { return }

    Write-Section '选择目标版本'
    Write-Host ("检测到 {0} 个已安装版本，请选择本次要处理的目标：" -f $script:VersionChoices.Count) -ForegroundColor Gray
    Write-Host ''
    for ($i = 0; $i -lt $script:VersionChoices.Count; $i++) {
        $c = $script:VersionChoices[$i]
        Write-Host ("  [{0}] {1,-18} {2}    {3} 个组件" -f ($i + 1), $c.Label, $c.Detail, $c.Count)
    }
    Write-Host '  [0] 全部版本          卸载并清理所有版本（含共享组件）'
    Write-Host ''
    Write-Host '  提示：直接按回车 = 全部版本' -ForegroundColor DarkGray

    while ($true) {
        $ans = Read-Host '请输入序号'
        if ([string]::IsNullOrWhiteSpace($ans)) { $ans = '0' }
        $ans = $ans -replace '[\[\]]', ''
        if ($ans -eq '0') { Set-TargetVersion 'all'; return }
        $idx = 0
        if ([int]::TryParse($ans, [ref]$idx) -and $idx -ge 1 -and $idx -le $script:VersionChoices.Count) {
            Set-TargetVersion $script:VersionChoices[$idx - 1].Filter
            return
        }
        Write-Warn '输入无效，请输入 0 或列表中的序号。'
    }
}

# ---------- 非 C 盘 / 自定义安装目录检测 ----------
function Resolve-CorelPathFromString {
    param([string]$Raw)
    if ([string]::IsNullOrWhiteSpace($Raw)) { return $null }
    $p = $Raw.Trim().Trim('"')
    # DisplayIcon 常见形式: "D:\...\coreldrw.exe,0"
    if ($p -match ',\s*-?\d+\s*$') { $p = $p -replace ',\s*-?\d+\s*$', '' }
    try {
        if (-not [System.IO.Path]::IsPathRooted($p)) { return $null }
        $p = [System.IO.Path]::GetFullPath($p)
    } catch { return $null }
    return $p.TrimEnd('\', '/')
}

function Get-TopCorelRoot {
    param([string]$Path)
    $cur = $Path
    $best = $null
    $root = [System.IO.Path]::GetPathRoot($cur)
    while ($cur -and $cur -ne $root) {
        if ((Split-Path $cur -Leaf) -match 'Corel|CorelDRAW|Photo-Paint|Ulead|XVL') { $best = $cur }
        $parent = Split-Path $cur -Parent
        if (-not $parent -or $parent -eq $cur) { break }
        $cur = $parent
    }
    return $best
}

function Remove-NestedPaths {
    param([string[]]$Paths)
    $list = @($Paths | Where-Object { $_ } | Sort-Object Length | Select-Object -Unique)
    $keep = @()
    foreach ($p in $list) {
        $nested = $false
        foreach ($q in $keep) {
            if ($p.StartsWith($q + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { $nested = $true; break }
        }
        if (-not $nested) { $keep += $p }
    }
    return $keep
}

# 从卸载注册表项的 InstallLocation / DisplayIcon / UninstallString 推导真实安装目录（可位于任意盘符）
function Get-ProductInstallTargets {
    param($Product)
    $raw = $Product.InstallLocation
    $resolved = Resolve-CorelPathFromString $raw
    if (-not $resolved -or -not (Test-Path -LiteralPath $resolved -ErrorAction SilentlyContinue)) {
        $raw = $Product.DisplayIcon
        $resolved = Resolve-CorelPathFromString $raw
    }
    if (-not $resolved -or -not (Test-Path -LiteralPath $resolved -ErrorAction SilentlyContinue)) {
        if ($Product.Uninstall -match '([A-Za-z]:\\[^"]+?\.(?:exe|msi))') {
            $resolved = Resolve-CorelPathFromString $Matches[1]
        }
    }
    if (-not $resolved) { return @() }
    if (Test-Path -LiteralPath $resolved -PathType Leaf) { $resolved = Split-Path $resolved -Parent }
    if (-not (Test-Path -LiteralPath $resolved -ErrorAction SilentlyContinue)) { return @() }

    # 找出路径中带版本号的那一层（如 CorelDRAW Graphics Suite 2026）
    $versionAncestor = $null
    $cur = $resolved
    $root = [System.IO.Path]::GetPathRoot($cur)
    while ($cur -and $cur -ne $root) {
        if (Test-VersionFolderMatch (Split-Path $cur -Leaf)) { $versionAncestor = $cur }
        $parent = Split-Path $cur -Parent
        if (-not $parent -or $parent -eq $cur) { break }
        $cur = $parent
    }
    $top = Get-TopCorelRoot $resolved
    if ($script:VersionFilter -eq 'all' -or $script:Aggressive) {
        return @(Remove-NestedPaths @($top, $resolved, $versionAncestor))
    }
    if ($versionAncestor) { return @($versionAncestor) }
    return @($top)
}

# 扫描所有固定磁盘上的常见 Corel 安装位置（含自定义盘符与自定义目录名）
function Get-CorelDriveRoots {
    $roots = @()
    try { $drives = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq [System.IO.DriveType]::Fixed }) } catch { return @() }
    foreach ($d in $drives) {
        $r = $d.RootDirectory.FullName
        foreach ($sub in @('Program Files\Corel', 'Program Files (x86)\Corel', 'Corel', 'CorelDRAW', 'Software\Corel', 'Apps\Corel')) {
            $p = Join-Path $r $sub
            if (Test-Path -LiteralPath $p -PathType Container -ErrorAction SilentlyContinue) { $roots += $p }
        }
        Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match 'Corel|CorelDRAW' } |
            ForEach-Object { $roots += $_.FullName }
    }
    return @($roots | Select-Object -Unique)
}

# 步骤 3：全盘搜索名称含 Corel 的文件/文件夹。
# 标准模式只匹配 "CorelDRAW" 与当前版本标识，避免误删 CorelCAD / Paint Shop Pro 等其它产品；
# 彻底模式(-Aggressive)才匹配所有 "Corel" 名称。
function Test-CorelScanName {
    param([string]$Name)
    # 全盘扫描只按名称关键字匹配；版本 token 过于宽泛（如 2022 会命中 iso2022.ps），
    # 版本级精确匹配由 Get-CorelDirectories 在已知 Corel 目录下完成。
    if ($script:Aggressive) { return ($Name -match 'Corel') }
    return ($Name -match 'CorelDRAW')
}

function Get-CorelScanRoots {
    $roots = @()
    $drives = @()
    try { $drives = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq [System.IO.DriveType]::Fixed }) } catch { }
    foreach ($d in $drives) {
        $r = $d.RootDirectory.FullName
        $roots += [pscustomobject]@{ P = $r; D = 1 }                 # 盘符根目录（识别 X:\Corel 等）
        foreach ($sub in @('Program Files', 'Program Files (x86)', 'ProgramData', 'Users', 'Corel', 'CorelDRAW', 'Software')) {
            $p = Join-Path $r $sub
            if (Test-Path -LiteralPath $p -PathType Container -ErrorAction SilentlyContinue) {
                $depth = $(if ($sub -eq 'Users') { 6 } else { 4 })
                $roots += [pscustomobject]@{ P = $p; D = $depth }
            }
        }
    }
    foreach ($p in @($env:APPDATA, $env:LOCALAPPDATA, (Join-Path $env:USERPROFILE 'Documents'), $env:TEMP)) {
        if ($p -and (Test-Path -LiteralPath $p -PathType Container -ErrorAction SilentlyContinue)) {
            $roots += [pscustomobject]@{ P = $p; D = 5 }
        }
    }
    return @($roots)
}

function Get-CorelFileScanTargets {
    $result = @()
    # 这些子树整体跳过：系统目录与工具自身
    $skipPrefixes = @(
        $env:SystemRoot,
        "$env:SystemDrive\`$Recycle.Bin",
        "$env:SystemDrive\System Volume Information",
        $script:RootDir
    )
    # 标准模式下额外保护的第三方软件目录（它们自带 CorelDRAW 格式导入插件，删了会损坏对方）
    $protectedPattern = '(?i)\\Adobe\\|\\Autodesk\\|\\Autodesk Application Manager\\'
    function Test-CorelScanSkip {
        param([string]$Path)
        foreach ($sp in $skipPrefixes) {
            if ($sp -and $Path.StartsWith($sp, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        if (-not $script:Aggressive -and $Path -match $protectedPattern) { return $true }
        return $false
    }
    $roots = @(Get-CorelScanRoots | Group-Object { $_.P.ToLowerInvariant() } | ForEach-Object {
        # 同一路径被多次命中时取较大的深度
        $_.Group | Sort-Object D -Descending | Select-Object -First 1
    })
    foreach ($r in $roots) {
        $skip = $false
        foreach ($sp in $skipPrefixes) {
            if ($sp -and $r.P.StartsWith($sp, [System.StringComparison]::OrdinalIgnoreCase)) { $skip = $true; break }
        }
        if ($skip) { continue }
        Write-Info ("扫描 {0} (深度 {1})" -f $r.P, $r.D)
        $stack = New-Object System.Collections.Stack
        $stack.Push([pscustomobject]@{ Path = $r.P; Depth = 0 })
        while ($stack.Count -gt 0) {
            $cur = $stack.Pop()
            try {
                foreach ($f in [System.IO.Directory]::EnumerateFiles($cur.Path)) {
                    $n = [System.IO.Path]::GetFileName($f)
                    if ((Test-CorelScanName $n) -and -not (Test-CorelScanSkip $f)) {
                        $result += [pscustomobject]@{ Type = '文件'; Path = $f; Name = $n; AggressiveOnly = $false; Matched = $true }
                    }
                }
                if ($cur.Depth -ge $r.D) { continue }
                foreach ($sub in [System.IO.Directory]::EnumerateDirectories($cur.Path)) {
                    $n = [System.IO.Path]::GetFileName($sub.TrimEnd('\', '/'))
                    if ((Test-CorelScanName $n) -and -not (Test-CorelScanSkip $sub)) {
                        $result += [pscustomobject]@{ Type = '文件夹'; Path = $sub; Name = $n; AggressiveOnly = $false; Matched = $true }
                    }
                    if (Test-CorelScanSkip $sub) { continue }
                    $item = Get-Item -LiteralPath $sub -Force -ErrorAction SilentlyContinue
                    if ($item -and ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { continue }
                    $stack.Push([pscustomobject]@{ Path = $sub; Depth = ($cur.Depth + 1) })
                }
            } catch { }
        }
    }
    # 多个扫描根可能重叠（如 C:\Users 与 %APPDATA%），按路径去重
    return @($result | Group-Object { $_.Path.ToLowerInvariant() } | ForEach-Object { $_.Group[0] })
}

function Get-CorelDirectories {
    $locations = @(
        @{ P = "$env:ProgramFiles\Corel";                 AG = $true },
        @{ P = "${env:ProgramFiles(x86)}\Corel";           AG = $true },
        @{ P = "$env:APPDATA\Corel";                       AG = $true },
        @{ P = "$env:LOCALAPPDATA\Corel";                  AG = $true },
        @{ P = "$env:USERPROFILE\Documents\Corel";         AG = $true },
        @{ P = "$env:USERPROFILE\Documents\Corel Cloud";   AG = $true },
        @{ P = "$env:PUBLIC\Documents\Corel";              AG = $true },
        @{ P = "$env:ProgramData\Corel";                   AG = $true }
    )
    # 追加其它固定磁盘（D:/E:/...）上的常见安装位置，避免只盯着 C 盘
    foreach ($extra in (Get-CorelDriveRoots)) { $locations += @{ P = $extra; AG = $true } }
    $locations = @($locations | Group-Object { $_.P.ToLowerInvariant() } | ForEach-Object { $_.Group[0] })

    $result = @()
    $products = @(Get-CorelInstalledProducts)
    # 仅当当前版本确实检测到已安装产品时，才把无年份的主安装目录纳入清理目标，
    # 避免在目标版本根本没安装时误删其它版本的程序文件。
    $anyProductMatched = @($products | Where-Object Matched).Count -gt 0
    foreach ($loc in $locations) {
        $p = $loc.P
        if (-not $p -or -not (Test-Path -LiteralPath $p)) { continue }
        if ($script:Aggressive) {
            $result += [pscustomobject]@{ Type = '文件夹'; Path = $p; Name = (Split-Path $p -Leaf); AggressiveOnly = $true; Matched = $true }
            continue
        }
        # 标准模式：仅列出版本匹配的子项；对产品主目录再下一层，
        # 以便按具体版本命中 "CorelDRAW Graphics Suite\<版本>" 这类结构。
        Get-ChildItem -LiteralPath $p -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            $item = $_
            if (Test-VersionPathMatch $item.Name) {
                $result += [pscustomobject]@{ Type = '文件夹'; Path = $item.FullName; Name = $item.Name; AggressiveOnly = $false; Matched = $true }
            } elseif ($item.Name -match 'CorelDRAW|Corel DESIGNER|Photo-Paint') {
                $childMatches = @(Get-ChildItem -LiteralPath $item.FullName -Directory -ErrorAction SilentlyContinue | Where-Object { Test-VersionFolderMatch $_.Name })
                foreach ($gc in $childMatches) {
                    $result += [pscustomobject]@{ Type = '文件夹'; Path = $gc.FullName; Name = $gc.Name; AggressiveOnly = $false; Matched = $true }
                }
                # 没有按版本命名的子目录时，说明这个无年份目录就是当前安装目录。
                if ($childMatches.Count -eq 0 -and $anyProductMatched -and $item.Name -match 'CorelDRAW|Corel DESIGNER') {
                    $versionedSiblings = @(Get-ChildItem -LiteralPath $p -Directory -ErrorAction SilentlyContinue | Where-Object {
                        $_.Name -match 'CorelDRAW|Corel DESIGNER' -and (Test-VersionFolderMatch $_.Name)
                    })
                    if ($versionedSiblings.Count -eq 0) {
                        $result += [pscustomobject]@{ Type = '文件夹'; Path = $item.FullName; Name = $item.Name; AggressiveOnly = $false; Matched = $true }
                    }
                }
            }
        }
        Get-ChildItem -LiteralPath $p -File -ErrorAction SilentlyContinue | ForEach-Object {
            if (Test-VersionPathMatch $_.Name) {
                $result += [pscustomobject]@{ Type = '文件'; Path = $_.FullName; Name = $_.Name; AggressiveOnly = $false; Matched = $true }
            }
        }
    }
    # Corel 安装程序日志（ ICA*.log ），始终列为可清理项（安全）
    foreach ($pattern in @('ICA*.log', 'ICA*.log.xml')) {
        Get-ChildItem -Path (Join-Path $env:TEMP $pattern) -File -ErrorAction SilentlyContinue | ForEach-Object {
            $result += [pscustomobject]@{ Type = '文件'; Path = $_.FullName; Name = $_.Name; AggressiveOnly = $false; Matched = $true }
        }
    }
    # 来自注册表 InstallLocation / DisplayIcon 的真实安装目录（可位于任意盘符或自定义路径）
    foreach ($prod in $products) {
        if ($script:VersionFilter -ne 'all' -and -not $prod.Matched) { continue }
        foreach ($target in (Get-ProductInstallTargets $prod)) {
            $result += [pscustomobject]@{ Type = '文件夹'; Path = $target; Name = (Split-Path $target -Leaf); AggressiveOnly = $false; Matched = $true }
        }
    }
    # 路径去重（不区分大小写）
    $result = @($result | Group-Object { $_.Path.ToLowerInvariant() } | ForEach-Object { $_.Group[0] })
    return @($result)
}

function Get-CorelRegistryKeys {
    $bases = @('HKCU:\SOFTWARE\Corel', 'HKLM:\SOFTWARE\Corel', 'HKLM:\SOFTWARE\WOW6432Node\Corel')
    $result = @()
    foreach ($base in $bases) {
        if (-not (Test-Path $base)) { continue }
        if ($script:Aggressive) {
            $result += [pscustomobject]@{ Type = '注册表'; Path = $base; Name = $base; AggressiveOnly = $true; Matched = $true }
            continue
        }
        Get-ChildItem -LiteralPath $base -ErrorAction SilentlyContinue | ForEach-Object {
            $child = $_
            if (Test-VersionPathMatch $child.PSChildName) {
                $result += [pscustomobject]@{ Type = '注册表'; Path = $child.PSPath; Name = $child.PSChildName; AggressiveOnly = $false; Matched = $true }
            } elseif ($child.PSChildName -match 'CorelDRAW|Corel DESIGNER|Photo-Paint') {
                # 例如 HKCU\SOFTWARE\Corel\CorelDRAW\24.0 —— 版本信息在下一层
                Get-ChildItem -LiteralPath $child.PSPath -ErrorAction SilentlyContinue | ForEach-Object {
                    if (Test-VersionFolderMatch $_.PSChildName) {
                        $result += [pscustomobject]@{ Type = '注册表'; Path = $_.PSPath; Name = $_.PSChildName; AggressiveOnly = $false; Matched = $true }
                    }
                }
            }
        }
    }
    # 官方列出的常见共享残留键（CUH/DIM/PCU 等）——仅彻底模式删除，避免影响其它 Corel 产品
    if ($script:Aggressive) {
        foreach ($shared in @(
            'HKCU:\SOFTWARE\Corel\CUH',
            'HKCU:\SOFTWARE\Corel\DIM',
            'HKCU:\SOFTWARE\Corel\OmniTracking',
            'HKCU:\SOFTWARE\Corel\PCU',
            'HKCU:\SOFTWARE\Corel\stubframework'
        )) {
            if (Test-Path $shared) {
                $result += [pscustomobject]@{ Type = '注册表'; Path = $shared; Name = $shared; AggressiveOnly = $true; Matched = $true }
            }
        }
    }
    return @($result)
}

function Get-CorelProcesses {
    return @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match 'Corel|coreldrw|corelpp|^cuh$|UpdateHelper|PhotoPaint|Ulead'
    })
}
function Get-CorelServices {
    return @(Get-Service -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -match 'Corel|CUH' -or $_.DisplayName -match 'Corel'
    })
}
function Get-CorelTasks {
    try {
        return @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
            $_.TaskName -match 'Corel|CUH' -or $_.TaskPath -match 'Corel'
        })
    } catch { return @() }
}
function Get-CorelMsiCache {
    $dir = Join-Path $env:WINDIR 'Installer'
    if (-not (Test-Path $dir)) { return @() }
    $result = @()
    $installer = $null
    try { $installer = New-Object -ComObject WindowsInstaller.Installer } catch { }
    Get-ChildItem -LiteralPath $dir -Filter '*.msi' -ErrorAction SilentlyContinue | ForEach-Object {
        $f = $_
        $title = ''
        if ($installer) {
            try {
                $db = $installer.OpenDatabase($f.FullName, 0)
                $si = $db.SummaryInformation
                $title = [string]$si.Property(2)   # PID_TITLE
                if (-not $title) {
                    $view = $db.OpenView("SELECT Value FROM Property WHERE Property = 'ProductName'")
                    $view.Execute()
                    $rec = $view.Fetch()
                    if ($rec) { $title = [string]$rec.StringData(1) }
                }
            } catch { }
        }
        if ($title -match 'Corel|Ghostscript' -or $f.Name -match 'Corel') {
            $result += [pscustomobject]@{
                Type = 'MSI缓存'; Name = $(if ($title) { $title } else { $f.Name }); Path = $f.FullName
                AggressiveOnly = $false; Matched = (Test-VersionMatch $title)
            }
        }
    }
    return @($result)
}

# ============ 扫描报告 ============
function Show-ScanReport {
    Write-Section '扫描检测报告'
    $products = Get-CorelInstalledProducts
    $dirs     = Get-CorelDirectories
    $keys     = Get-CorelRegistryKeys
    $procs    = Get-CorelProcesses
    $svcs     = Get-CorelServices
    $tasks    = Get-CorelTasks
    $msis     = Get-CorelMsiCache

    Write-Host ("版本过滤: {0}    模式: {1}" -f $script:VersionFilter, $(if ($script:Aggressive) { '彻底(Aggressive)' } else { '标准' })) -ForegroundColor DarkGray
    Write-Host ''

    Write-Host ("[已安装产品] {0} 项" -f $products.Count) -ForegroundColor Cyan
    if ($products.Count) {
        $products | ForEach-Object {
            $mark = if ($_.Matched) { '*' } else { ' ' }
            Write-Host ("  {0} {1,-45} 版本={2,-8} GUID={3}" -f $mark, $_.Name, $_.Version, $_.Guid) -ForegroundColor $(if ($_.Matched) { 'White' } else { 'DarkGray' })
            if ($_.InstallLocation) {
                Write-Host ("       安装位置: {0}" -f $_.InstallLocation) -ForegroundColor DarkGray
            }
        }
    } else { Write-Host '  (无)' -ForegroundColor DarkGray }

    Write-Host ("`n[残留文件夹/文件] {0} 项" -f $dirs.Count) -ForegroundColor Cyan
    if ($dirs.Count) { $dirs | ForEach-Object { Write-Host ("  [{0}] {1}" -f $_.Type, $_.Path) -ForegroundColor White } }
    else { Write-Host '  (无)' -ForegroundColor DarkGray }

    Write-Host ("`n[注册表项] {0} 项" -f $keys.Count) -ForegroundColor Cyan
    if ($keys.Count) { $keys | ForEach-Object { Write-Host ("  {0}" -f $_.Path) -ForegroundColor White } }
    else { Write-Host '  (无)' -ForegroundColor DarkGray }

    Write-Host ("`n[运行中进程] {0} 项" -f $procs.Count) -ForegroundColor Cyan
    $procs | ForEach-Object { Write-Host ("  {0} (PID {1})" -f $_.ProcessName, $_.Id) -ForegroundColor White }
    if (-not $procs.Count) { Write-Host '  (无)' -ForegroundColor DarkGray }

    Write-Host ("`n[相关服务] {0} 项 / [计划任务] {1} 项" -f $svcs.Count, $tasks.Count) -ForegroundColor Cyan
    $svcs | ForEach-Object { Write-Host ("  服务: {0} ({1})" -f $_.DisplayName, $_.Name) -ForegroundColor White }
    $tasks | ForEach-Object { Write-Host ("  任务: {0}{1}" -f $_.TaskPath, $_.TaskName) -ForegroundColor White }
    if (-not $svcs.Count -and -not $tasks.Count) { Write-Host '  (无)' -ForegroundColor DarkGray }

    Write-Host ("`n[Windows Installer 缓存中的 Corel MSI] {0} 项 (仅报告，不自动删除)" -f $msis.Count) -ForegroundColor Cyan
    $msis | ForEach-Object { Write-Host ("  {0} -> {1}" -f $_.Name, $_.Path) -ForegroundColor DarkGray }

    Write-Host ''
    Write-Host '说明: 带 * 的产品为当前版本过滤条件下将处理的目标。' -ForegroundColor DarkGray
    Write-Log "扫描完成: 产品=$($products.Count) 文件夹=$($dirs.Count) 注册表=$($keys.Count) 进程=$($procs.Count) 服务=$($svcs.Count) 任务=$($tasks.Count) MSI=$($msis.Count)"
}

# ============ 备份 ============
function Backup-Registry {
    if ($script:SkipBackup) { Write-Warn '已通过 -SkipBackup 跳过备份。'; return }
    Write-Section '备份注册表'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $dest = Join-Path $script:BackupRoot $stamp
    if (-not (Test-Path -LiteralPath $dest)) { New-Item -ItemType Directory -Path $dest -Force | Out-Null }

    $targets = @(
        @{ Key = 'HKLM\SOFTWARE\Corel';                                  File = 'HKLM-SOFTWARE-Corel.reg' },
        @{ Key = 'HKLM\SOFTWARE\WOW6432Node\Corel';                      File = 'HKLM-WOW6432Node-SOFTWARE-Corel.reg' },
        @{ Key = 'HKCU\SOFTWARE\Corel';                                  File = 'HKCU-SOFTWARE-Corel.reg' },
        @{ Key = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; File = 'HKLM-Uninstall.reg' },
        @{ Key = 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; File = 'HKLM-WOW-Uninstall.reg' },
        @{ Key = 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; File = 'HKCU-Uninstall.reg' }
    )
    $count = 0
    foreach ($t in $targets) {
        $out = Join-Path $dest $t.File
        Write-Action ("导出 {0} -> {1}" -f $t.Key, $out)
        if ($script:DryRun) { continue }
        # reg export 对不存在的键会报错，忽略即可
        & reg.exe export $t.Key $out /y 2>$null | Out-Null
        if (Test-Path -LiteralPath $out) { $count++ }
    }
    Write-Ok ("注册表备份完成: {0} 个文件，目录: {1}" -f $count, $dest)
}

# ============ 停止进程 ============
function Stop-CorelProcesses {
    $procs = Get-CorelProcesses
    if (-not $procs.Count) { Write-Info '没有运行中的 Corel 进程。'; return }
    foreach ($p in $procs) {
        Write-Action ("结束进程 {0} (PID {1})" -f $p.ProcessName, $p.Id)
        if ($script:DryRun) { continue }
        try { Stop-Process -Id $p.Id -Force -ErrorAction Stop; Write-Ok ("已结束 {0}" -f $p.ProcessName) }
        catch { Write-Warn ("无法结束 {0}: {1}" -f $p.ProcessName, $_.Exception.Message) }
    }
}

# ============ 卸载 ============
function Invoke-CorelUninstall {
    Write-Section '卸载 CorelDRAW 产品（顺序: Shell 扩展 -> Ghostscript -> 主程序 -> 其它）'
    $products = @(Get-CorelInstalledProducts | Where-Object { $_.Matched })
    if (-not $products.Count) { Write-Info '未检测到匹配的产品，跳过卸载。'; return }
    Write-Info ("将卸载 {0} 个产品。" -f $products.Count)
    foreach ($p in $products) {
        Write-Action ("卸载: {0}" -f $p.Name)
        if ($script:DryRun) { continue }

        $isGuid = $p.Guid -match '^\{[0-9A-Fa-f\-]{36}\}$'
        try {
            if ($isGuid) {
                # MSI 产品：使用标准化的被动静默卸载命令
                $args = '/x {0} /passive /norestart' -f $p.Guid
                $proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList $args -Wait -PassThru -ErrorAction Stop
                if ($proc.ExitCode -notin @(0, 3010)) { Write-Warn ("{0} 卸载返回码 {1}（可能仍需重启或存在依赖）" -f $p.Name, $proc.ExitCode) }
                else { Write-Ok ("已卸载: {0}" -f $p.Name) }
            } elseif ($p.Quiet) {
                Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c {0}' -f $p.Quiet) -Wait -ErrorAction Stop
                Write-Ok ("已卸载: {0}" -f $p.Name)
            } elseif ($p.Uninstall) {
                Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c {0}' -f $p.Uninstall) -Wait -ErrorAction Stop
                Write-Ok ("已卸载: {0}" -f $p.Name)
            } else {
                Write-Warn ("{0} 没有可用的卸载命令，请手动卸载。" -f $p.Name)
            }
        } catch {
            Write-Warn ("卸载 {0} 时出错: {1}" -f $p.Name, $_.Exception.Message)
        }
    }
    Write-Info '卸载阶段结束。建议重启后再执行清理。'
}

# ============ 残留清理 ============
# 安排在系统重启时删除被占用的文件（相当于系统级的“文件粉碎/解锁删除”）
function Schedule-DeleteOnReboot {
    param([string]$Path)
    if (-not $script:PendingDeleteSupported) {
        Write-Warn "无法安排重启删除（原生 API 不可用）: $Path"
        return $false
    }
    try {
        # MOVEFILE_DELAY_UNTIL_REBOOT = 0x4，第二个参数为 null 表示删除
        $ok = [CorelCleanerNative]::MoveFileEx($Path, $null, 0x4)
        if ($ok) {
            Write-Warn "文件被占用，已安排重启后删除: $Path"
            return $true
        }
        Write-Warn "安排重启删除失败 (Win32 错误 $([Runtime.InteropServices.Marshal]::GetLastWin32Error())): $Path"
        return $false
    } catch {
        Write-Warn "安排重启删除失败: $($_.Exception.Message)"
        return $false
    }
}

# 强制删除：普通删除 -> 取得所有权并授权管理员 -> 删除 -> 重启后删除
function Remove-CorelItemForce {
    param([string]$Path)
    if ($script:DryRun) { Write-Action ("删除 {0}" -f $Path); return }

    try {
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
        Write-Ok ("已删除: {0}" -f $Path)
        return
    } catch { }

    try {
        $isDir = Test-Path -LiteralPath $Path -PathType Container
        if ($isDir) {
            & takeown.exe /f $Path /r /d y 2>$null | Out-Null
            & icacls.exe $Path /grant '*S-1-5-32-544:(F)' /t /q 2>$null | Out-Null
        } else {
            & takeown.exe /f $Path 2>$null | Out-Null
            & icacls.exe $Path /grant '*S-1-5-32-544:(F)' 2>$null | Out-Null
        }
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
        Write-Ok ("已删除（取得所有权后）: {0}" -f $Path)
        return
    } catch { }

    Schedule-DeleteOnReboot $Path
}

# 步骤 3 的执行入口
function Invoke-DeepFileClean {
    Write-Section '步骤 3：全盘搜索并清理 Corel 相关文件'
    Write-Info '正在枚举所有固定磁盘，文件较多时可能需要几分钟...'
    $targets = @(Get-CorelFileScanTargets)
    if (-not $targets.Count) { Write-Info '未发现额外的 Corel 文件。'; return }

    Write-Info ("发现 {0} 项 Corel 文件/文件夹：" -f $targets.Count)
    $targets | ForEach-Object { Write-Host ("  [{0}] {1}" -f $_.Type, $_.Path) -ForegroundColor White }
    if (-not (Confirm-Action ("即将删除以上 {0} 项，是否继续？（无法删除的文件会自动安排在重启后删除）" -f $targets.Count))) {
        Write-Warn '已取消全盘文件清理。'
        return
    }
    foreach ($t in $targets) { Remove-CorelItemForce $t.Path }
    Write-Ok '全盘文件清理完成。如有文件被安排重启删除，请重启电脑。'
}

function Remove-CorelResiduals {
    Write-Section '清理残留文件与注册表'

    $dirs = @(Get-CorelDirectories | Where-Object { $_.Matched })
    $keys = @(Get-CorelRegistryKeys | Where-Object { $_.Matched })
    $svcs = @(Get-CorelServices)
    $tasks = @(Get-CorelTasks)

    Write-Info ("目标: {0} 个文件/文件夹, {1} 个注册表项{2}" -f $dirs.Count, $keys.Count, $(if ($svcs.Count -or $tasks.Count) { ", $($svcs.Count) 个服务, $($tasks.Count) 个计划任务" } else { '' }))

    # 1) 文件与文件夹（含被占用文件的所有权接管与重启删除）
    foreach ($d in $dirs) {
        Write-Action ("删除 [{0}] {1}" -f $d.Type, $d.Path)
        Remove-CorelItemForce $d.Path
    }

    # 2) 注册表
    foreach ($k in $keys) {
        Write-Action ("删除注册表项 {0}" -f $k.Path)
        if ($script:DryRun) { continue }
        try {
            if (Test-Path $k.Path) {
                Remove-Item -LiteralPath $k.Path -Recurse -Force -ErrorAction Stop
                Write-Ok ("已删除: {0}" -f $k.Path)
            }
        } catch {
            Write-Warn ("删除注册表失败 {0}: {1}" -f $k.Path, $_.Exception.Message)
        }
    }

    # 3) 服务与计划任务（仅彻底模式；标准模式下仅报告，避免误删）
    if ($script:Aggressive) {
        foreach ($s in $svcs) {
            Write-Action ("停止并删除服务 {0}" -f $s.Name)
            if ($script:DryRun) { continue }
            try {
                Stop-Service -Name $s.Name -Force -ErrorAction SilentlyContinue
                & sc.exe delete $s.Name 2>$null | Out-Null
                Write-Ok ("已处理服务: {0}" -f $s.Name)
            } catch { Write-Warn ("处理服务失败 {0}: {1}" -f $s.Name, $_.Exception.Message) }
        }
        foreach ($t in $tasks) {
            Write-Action ("删除计划任务 {0}{1}" -f $t.TaskPath, $t.TaskName)
            if ($script:DryRun) { continue }
            try {
                Unregister-ScheduledTask -TaskName $t.TaskName -TaskPath $t.TaskPath -Confirm:$false -ErrorAction Stop
                Write-Ok ("已删除任务: {0}" -f $t.TaskName)
            } catch { Write-Warn ("删除任务失败 {0}: {1}" -f $t.TaskName, $_.Exception.Message) }
        }
    } elseif ($svcs.Count -or $tasks.Count) {
        Write-Warn '检测到相关服务/计划任务，但标准模式不会删除它们；如需清理请使用 -Aggressive 彻底模式。'
    }

    Write-Ok '残留清理阶段结束。'
}

# ============ 版本表 ============
# ---------- VC++ 运行库排错（Corel KB 131017，仅用于 Entry Point Not Found / MSVCP 损坏） ----------
function Get-VCRedistProducts {
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    $result = @()
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue | ForEach-Object {
            $k = $_
            $name = $k.GetValue('DisplayName')
            if (-not $name -or $name -notmatch 'Microsoft Visual C\+\+.*Redistributable') { return }
            if ($name -match '\((x64|x86)\)') { $arch = $Matches[1] } else { $arch = '-' }
            if ($name -match 'v14 Redistributable') { $yr = '2015-2022' }
            elseif ($name -match '(2005|2008|2010|2012|2013|2015|2017|2019|2022)') { $yr = $Matches[1] } else { $yr = '-' }
            # KB 131017 针对的是 2015/2017/2019/2022 这一代（v14）运行库；
            # 2005/2008/2010/2013 等老版本默认不动，避免扩大影响面。
            $targeted = ($yr -in @('2015', '2017', '2019', '2022', '2015-2022'))
            $result += [pscustomobject]@{
                Name     = $name
                Version  = $k.GetValue('DisplayVersion')
                Guid     = $k.PSChildName
                Arch     = $arch
                Year     = $yr
                Targeted = $targeted
            }
        }
    }
    return @($result | Sort-Object Name)
}

function Invoke-VCRedistReset {
    Write-Section 'VC++ 运行库排错模式（Corel 官方 KB 131017）'
    Write-Warn '注意：Microsoft Visual C++ Redistributable 是系统共享运行库，卸载后其它软件可能无法启动！'
    Write-Info '官方排错流程：完全卸载 CorelDRAW -> 卸载 VC++ (x64)/(x86) -> 重启 -> DISM/SFC 修复 -> 重新安装最新版 VC++ -> 重装 CorelDRAW。'
    Write-Info '此模式仅用于修复 "Entry point not found / MSVCP 损坏" 或安装冲突，并非常规卸载的必要步骤。'
    Write-Info '常规卸载只需要工具菜单 3/5 处理的 Shell Extension、Ghostscript、CorelDRAW 主程序、VSTA 等。'

    $items = @(Get-VCRedistProducts)
    if (-not $items.Count) { Write-Info '未检测到已安装的 VC++ Redistributable。'; return }
    $targets = @($items | Where-Object Targeted)
    Write-Info ("检测到 {0} 项，其中 {1} 项属于 2015-2022 (v14) 系列（本次目标）：" -f $items.Count, $targets.Count)
    $items | ForEach-Object {
        Write-Host ("  {0} [{1}/{2}] {3}" -f $(if ($_.Targeted) { '>' } else { ' ' }), $_.Year, $_.Arch, $_.Name) -ForegroundColor $(if ($_.Targeted) { 'White' } else { 'DarkGray' })
    }
    if (-not $targets.Count) { Write-Info '没有需要处理的 2015-2022 系列 VC++ 运行库。'; return }

    if (-not (Confirm-Action ("即将卸载以上 {0} 项 VC++ 运行库（会影响其它软件），是否继续？老版本 2005/2008/2010/2013 不会被卸载。" -f $targets.Count))) {
        Write-Warn '已取消。VC++ 运行库保持不变。'
        return
    }
    if (-not $script:SkipBackup -and -not $script:DryRun) { Backup-Registry }

    foreach ($item in $targets) {
        if ($item.Guid -notmatch '^\{[0-9A-Fa-f\-]{36}\}$') { Write-Warn ("跳过非标准 GUID: {0}" -f $item.Name); continue }
        Write-Action ("卸载 {0}" -f $item.Name)
        if ($script:DryRun) { continue }
        try {
            $proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList ('/x {0} /passive /norestart' -f $item.Guid) -Wait -PassThru -ErrorAction Stop
            if ($proc.ExitCode -notin @(0, 3010)) { Write-Warn ("{0} 返回码 {1}" -f $item.Name, $proc.ExitCode) }
            else { Write-Ok ("已卸载: {0}" -f $item.Name) }
        } catch { Write-Warn ("卸载失败 {0}: {1}" -f $item.Name, $_.Exception.Message) }
    }

    if (-not $script:DryRun -and (Confirm-Action '是否执行 DISM / SFC 系统文件修复？（耗时较长）')) {
        Write-Info '运行 DISM /Online /Cleanup-Image /RestoreHealth ...'
        & DISM.exe /Online /Cleanup-Image /RestoreHealth 2>$null | Out-Null
        Write-Info '运行 sfc /scannow ...'
        & sfc.exe /scannow 2>$null | Out-Null
        Write-Ok '系统文件修复已执行。'
    }

    if (-not $script:DryRun) {
        Write-Section '最后一步：必须重新安装 VC++ 运行库'
        Write-Host '  x64: https://aka.ms/vs/17/release/vc_redist.x64.exe' -ForegroundColor Cyan
        Write-Host '  x86: https://aka.ms/vs/17/release/vc_redist.x86.exe' -ForegroundColor Cyan
        Write-Host '  说明页: https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist' -ForegroundColor Cyan
        Write-Warn '装回 VC++ 运行库后再重新安装 CorelDRAW，否则 CorelDRAW 及大量其它软件都无法启动。'
    }
}

function Show-VersionTable {
    Write-Section 'CorelDRAW 版本对照表（内部版本号 <-> 年份）'
    Write-Host ("  {0,-8} {1,-10} {2}" -f '版本号', '年份/代号', '匹配 Token') -ForegroundColor Cyan
    foreach ($r in $VERSION_INFO) {
        Write-Host ("  {0,-8} {1,-10} {2}" -f $r.N, $r.Y, ($r.T -join ', ')) -ForegroundColor White
    }
    Write-Host ''
    Write-Info '用法示例: -Version 2022  或  -Version 24.0  或  -Version X8'
}

# ============ 流程编排 ============
function Invoke-Scan      { Show-ScanReport }
function Invoke-Backup    { Backup-Registry }
function Invoke-Uninstall {
    if (-not (Confirm-Action '即将卸载检测到的 CorelDRAW 产品，是否继续？')) { Write-Warn '已取消卸载。'; return }
    Backup-Registry      # 卸载会改写 Uninstall 分支，先导出备份
    Stop-CorelProcesses
    Invoke-CorelUninstall
}
function Invoke-Clean {
    $count = @(Get-CorelDirectories | Where-Object Matched).Count + @(Get-CorelRegistryKeys | Where-Object Matched).Count
    if (-not (Confirm-Action ("即将清理约 {0} 项残留文件/注册表，建议先备份并重启，是否继续？" -f $count))) { Write-Warn '已取消清理。'; return }
    Backup-Registry      # 删除注册表前先导出，保证任何删除都可回滚
    Stop-CorelProcesses
    Remove-CorelResiduals
}
function Invoke-DeepScan { Invoke-DeepFileClean }

function Invoke-Full {
    Show-ScanReport
    if (-not (Confirm-Action '即将执行一键彻底清理（备份 -> 卸载 -> 删除文件与注册表残留 -> 全盘搜索），是否继续？')) { Write-Warn '已取消。'; return }
    Backup-Registry                       # 步骤 4 前置：先备份注册表
    Stop-CorelProcesses
    Invoke-CorelUninstall                 # 步骤 1：按官方顺序卸载
    Remove-CorelResiduals                 # 步骤 2 + 4：删残留文件夹与注册表
    # 步骤 3：全盘搜索并删除 Corel 相关文件（被占用文件自动安排重启删除）
    if ($script:DeepScan -or $script:Aggressive -or (Confirm-Action '步骤 3：是否全盘搜索并删除 Corel 相关文件？（扫描可能耗时数分钟）')) {
        Invoke-DeepFileClean
    }
    Write-Section '完成'
    Write-Ok '全部操作完成。强烈建议重启电脑，然后重新扫描确认无残留。'
    if (-not $script:DryRun) {
        Write-Host ''
        Write-Host '提示: 重新安装 CorelDRAW 时，若之前安装失败，可再次运行本工具的安装前预清理模式。' -ForegroundColor DarkGray
    }
}
function Invoke-PreInstall {
    Write-Section '安装前预清理（修复安装失败 / 安装程序卡住）'
    Show-ScanReport
    if (-not (Confirm-Action '即将备份并清理残留（不主动卸载正常产品），是否继续？')) { Write-Warn '已取消。'; return }
    Backup-Registry
    Stop-CorelProcesses
    Remove-CorelResiduals
    Write-Ok '预清理完成，现在可以重新运行 CorelDRAW 安装程序。'
}

# ============ 交互菜单（简洁版：主菜单只留 4 个常用选项） ============
function Show-AdvancedMenu {
    while ($true) {
        Write-Host ''
        Write-Host ('=' * 56) -ForegroundColor DarkCyan
        Write-Host '                  高级选项' -ForegroundColor Cyan
        Write-Host ('=' * 56) -ForegroundColor DarkCyan
        Write-Host '  [1] 重装前清理    安装失败或重装前使用'
        Write-Host '  [2] 报错排错      VC++ 运行库相关报错时使用'
        Write-Host '  [0] 返回主菜单    回到上一级'
        Write-Host ''
        Write-Host '  提示：直接按回车即可返回主菜单' -ForegroundColor DarkGray
        $c = Read-Host '请输入序号'
        if ([string]::IsNullOrWhiteSpace($c)) { $c = '0' }
        $c = $c -replace '[\[\]]', ''
        switch ($c) {
            '1' { Invoke-PreInstall }
            '2' { Invoke-VCRedistReset }
            '0' { return }
            default { Write-Warn '输入无效，请输入 0 - 2 之间的序号。' }
        }
    }
}

function Show-Menu {
    # 多版本共存时先让用户选目标版本；命令行已用 -Version 指定则不打扰
    if (-not $script:VersionPrompted -and $script:VersionFilter -eq 'all') {
        $script:VersionPrompted = $true
        Select-TargetVersion
    }
    while ($true) {
        $multi = $script:VersionChoices.Count -gt 1
        Write-Host ''
        Write-Host ('=' * 56) -ForegroundColor DarkCyan
        Write-Host '         CorelDRAW 卸载与清理工具' -ForegroundColor Cyan
        Write-Host ('=' * 56) -ForegroundColor DarkCyan
        if ($script:VersionFilter -eq 'all') {
            Write-Host '  目标版本: 全部版本' -ForegroundColor DarkGray
        } else {
            Write-Host ('  目标版本: {0}（仅处理该版本）' -f $script:VersionFilter) -ForegroundColor Yellow
        }
        Write-Host ''
        Write-Host '  [1] 一键清理      自动完成全部卸载与清理步骤'
        Write-Host '  [2] 扫描检测      查看安装与残留，不改动系统'
        Write-Host '  [3] 清理残留      适用于已卸载后的情况'
        Write-Host '  [4] 高级选项      重装前清理、报错排错'
        if ($multi) { Write-Host '  [5] 切换版本      只处理其中的某一个 CorelDRAW 版本' }
        Write-Host '  [0] 退出程序      关闭本工具'
        Write-Host ''
        Write-Host '  提示：直接按回车即可选择 [1]' -ForegroundColor DarkGray
        $choice = Read-Host '请输入序号'
        if ([string]::IsNullOrWhiteSpace($choice)) { $choice = '1' }
        $choice = $choice -replace '[\[\]]', ''
        switch ($choice) {
            '1' { $script:DeepScan = $true; Invoke-Full }
            '2' { Invoke-Scan }
            '3' { Invoke-Clean }
            '4' { Show-AdvancedMenu }
            '5' {
                if ($multi) { Select-TargetVersion }
                else { Write-Warn '输入无效，请输入 0 - 4 之间的序号。' }
            }
            '0' { return }
            default { Write-Warn ('输入无效，请输入 0 - {0} 之间的序号。' -f $(if ($multi) { 5 } else { 4 })) }
        }
    }
}

# ============ 主入口 ============
function Main {
    if (-not (Test-IsAdmin)) {
        Write-Warn '当前不是管理员权限，正在尝试自动以管理员身份重新启动...'
        try {
            $pairs = $PSBoundParameters.GetEnumerator() | ForEach-Object {
                if ($_.Value -is [System.Management.Automation.SwitchParameter]) { '-' + $_.Key }
                else { '-{0} "{1}"' -f $_.Key, $_.Value }
            }
            if ($PSCommandPath) {
                # 以 .ps1 方式运行：用 powershell.exe 重新启动脚本
                $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath)) + $pairs
                Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs -ErrorAction Stop
            } else {
                # 已被 PS2EXE 编译成 exe：直接以管理员身份重启自身
                $selfExe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
                Start-Process -FilePath $selfExe -ArgumentList $pairs -Verb RunAs -ErrorAction Stop
            }
            return
        } catch {
            Write-Err '无法自动提权，请右键 -> 以管理员身份运行本工具。'
            return
        }
    }

    Write-Section 'CorelDRAW 安装与卸载清理工具'
    foreach ($bannerLine in @(
            ("作者: {0}" -f $script:Author),
            ("仓库: {0}" -f $script:RepoUrl),
            ("版本: v{0} · {1}" -f $script:ToolVersion, $script:LicenseName))) {
        Write-Host ("  $bannerLine") -ForegroundColor DarkGray
        Write-Log $bannerLine
    }
    Write-Info ("日志: {0}" -f $script:LogPath)
    if ($script:DryRun) { Write-Warn '预演模式 (-DryRun)：不会实际删除任何内容。' }
    if ($script:Aggressive) { Write-Warn '彻底模式 (-Aggressive)：会删除所有 Corel 残留，可能影响其它 Corel 产品！' }

    switch ($Mode) {
        'Menu'       { Show-Menu }
        'Scan'       { Invoke-Scan }
        'Backup'     { Invoke-Backup }
        'Uninstall'  { Invoke-Uninstall }
        'Clean'      { Invoke-Clean }
        'Full'       { Invoke-Full }
        'PreInstall' { Invoke-PreInstall }
        'DeepScan'   { Invoke-DeepFileClean }
        'VCRedist'   { Invoke-VCRedistReset }
    }
}

Main
