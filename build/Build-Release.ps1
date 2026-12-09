#Requires -Version 5.1
<#
.SYNOPSIS
    Build release artifacts for CorelDRAW Cleaner.

.DESCRIPTION
    Produces, into -OutDir:
      * CorelDRAW-Cleaner.exe          compiled with PS2EXE (requires admin manifest)
      * CorelDRAW-Cleaner-v<ver>.zip   portable package (.ps1 + launcher + README + LICENSE)
      * SHA256SUMS.txt                 checksums for both files

    Used by .github/workflows/release.yml; can also be run locally:
        powershell -ExecutionPolicy Bypass -File .\build\Build-Release.ps1 -Version 1.2.1

.PARAMETER Version
    Version stamped into the exe metadata and the zip file name.

.PARAMETER OutDir
    Output directory, defaults to <repo>\dist.

.PARAMETER NoExe
    Skip the PS2EXE step and only build the portable zip.
#>
[CmdletBinding()]
param(
    [string]$Version = '1.2.1',
    [string]$OutDir,
    [switch]$NoExe
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $repoRoot 'dist' }

$scriptPath = Join-Path $repoRoot 'CorelDRAW-Cleaner.ps1'
if (-not (Test-Path $scriptPath)) { throw "Main script not found: $scriptPath" }

# Locate the launcher by extension so no non-ASCII literal is needed here.
$launcher = @(Get-ChildItem -LiteralPath $repoRoot -Filter '*.cmd' -File)
if ($launcher.Count -ne 1) { throw "Expected exactly one .cmd launcher in $repoRoot, found $($launcher.Count)." }
$launcher = $launcher[0].FullName

$readme = Join-Path $repoRoot 'README.md'
foreach ($f in @($launcher, $readme)) {
    if (-not (Test-Path $f)) { throw "Required file not found: $f" }
}

# Version guard: the constant inside the script feeds the console banner and the log
# header, the -Version parameter feeds the exe metadata. They must agree on every release.
$versionPattern = '(?m)^' + [regex]::Escape('$script:ToolVersion') + "\s*=\s*'([^']*)'"
$scriptText = Get-Content -LiteralPath $scriptPath -Raw -Encoding UTF8
if ($scriptText -match $versionPattern) {
    $toolVersion = $Matches[1]
    if ($toolVersion -ne $Version) {
        $msg = 'Version mismatch: -Version {0} but CorelDRAW-Cleaner.ps1 declares {1}. Update $script:ToolVersion in the script before tagging.' -f $Version, $toolVersion
        throw $msg
    }
    Write-Host "[0/4] Version check: $toolVersion (script and build agree)"
} else {
    throw 'Could not find $script:ToolVersion in CorelDRAW-Cleaner.ps1.'
}

# Optional branding assets: exe icon and licence shipped with the portable package.
$iconFile = Join-Path $repoRoot 'public\icon.ico'
$licenseFile = Join-Path $repoRoot 'LICENSE'

# ---------------------------------------------------------------- workspace
if (Test-Path $OutDir) { Remove-Item -LiteralPath $OutDir -Recurse -Force }
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$stageDir = Join-Path $OutDir 'pkg'
$pkgName = 'CorelDRAW-Cleaner'
$pkgDir = Join-Path $stageDir $pkgName
New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null

Write-Host "[1/4] Staging portable package"
Copy-Item -LiteralPath $scriptPath -Destination $pkgDir
Copy-Item -LiteralPath $launcher   -Destination $pkgDir
Copy-Item -LiteralPath $readme     -Destination $pkgDir
if (Test-Path $licenseFile) {
    Copy-Item -LiteralPath $licenseFile -Destination $pkgDir
} else {
    Write-Warning 'LICENSE not found, portable package will ship without it.'
}

# ---------------------------------------------------------------- exe
$exePath = Join-Path $OutDir 'CorelDRAW-Cleaner.exe'
if (-not $NoExe) {
    Write-Host "[2/4] Compiling exe with PS2EXE"
    if (-not (Get-Module -ListAvailable -Name ps2exe)) {
        Write-Host '      ps2exe module missing, installing from PSGallery...'
        if (-not (Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue)) {
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope CurrentUser -Confirm:$false | Out-Null
        }
        Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction SilentlyContinue
        Install-Module ps2exe -Scope CurrentUser -Force -AllowClobber -Confirm:$false -Repository PSGallery -ErrorAction Stop
    }
    Import-Module ps2exe -Force -ErrorAction Stop

    $ps2exeArgs = @{
        inputFile   = $scriptPath
        outputFile  = $exePath
        requireAdmin = $true   # UAC manifest, replaces the .cmd launcher
        x64         = $true
        supportOS   = $true
        title       = 'CorelDRAW 安装与卸载清理工具'
        description  = 'CorelDRAW Cleaner - official-KB based uninstall / leftover cleanup tool'
        product     = 'CorelDRAW Cleaner'
        company     = 'WOSAI STUDIO'
        copyright   = '(c) WOSAI STUDIO'
        version     = $Version
    }
    # NOTE: title/description carry non-ASCII text; keep them through .NET, not the console.
    if (Test-Path $iconFile) {
        $ps2exeArgs['iconFile'] = $iconFile
    } else {
        Write-Warning 'public\icon.ico not found, exe will keep the default icon.'
    }
    Invoke-PS2EXE @ps2exeArgs
    if (-not (Test-Path $exePath)) { throw 'PS2EXE did not produce the expected exe.' }
} else {
    Write-Host '[2/4] Skipping exe (NoExe)'
}

# ---------------------------------------------------------------- zip
Write-Host '[3/4] Creating portable zip'
$zipPath = Join-Path $OutDir ("CorelDRAW-Cleaner-v{0}.zip" -f $Version)
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory(
    $stageDir,
    $zipPath,
    [System.IO.Compression.CompressionLevel]::Optimal,
    $false)
Remove-Item -LiteralPath $stageDir -Recurse -Force

# ---------------------------------------------------------------- checksums
Write-Host '[4/4] Writing SHA256SUMS.txt'
$sums = Join-Path $OutDir 'SHA256SUMS.txt'
$targets = @($zipPath)
if (Test-Path $exePath) { $targets = @($exePath) + $targets }
$lines = foreach ($t in $targets) {
    $h = (Get-FileHash -LiteralPath $t -Algorithm SHA256).Hash.ToLower()
    '{0}  {1}' -f $h, (Split-Path -Leaf $t)
}
# 强制 LF：保证 Git Bash / WSL 的 `sha256sum -c` 也能直接校验（Windows certutil 不受影响）
[System.IO.File]::WriteAllText($sums, (($lines -join "`n") + "`n"), [System.Text.ASCIIEncoding]::new())

Write-Host ''
Write-Host 'Build finished:'
foreach ($t in ($targets + $sums)) {
    Write-Host ('  {0,-34} {1,10:N0} bytes' -f (Split-Path -Leaf $t), (Get-Item -LiteralPath $t).Length)
}
