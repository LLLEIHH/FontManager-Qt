<#
.SYNOPSIS
    Package a slim, portable, double-click-ready FontManagerQt Windows x64 release folder.
.DESCRIPTION
    Deploys only the Qt 6 runtime DLLs and QML modules actually used by FontManagerQt
    (Basic style only; strips unused Fusion/Material/Imagine/Universal/FluentWinUI3 styles
    and software OpenGL fallback) into dist/FontManagerQt-win-x64/.
#>
param(
    [string]$QtBinDir = "C:\Qt\6.8.2\msvc2022_64\bin",
    [string]$BuildDir = "qt-ui\build",
    [string]$OutDir = "dist\FontManagerQt-win-x64"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$BuildPath = if ([System.IO.Path]::IsPathRooted($BuildDir)) { $BuildDir } else { Join-Path $RepoRoot $BuildDir }
$ExeSrc = Join-Path $BuildPath "FontManagerQt.exe"
$QmlDir = Join-Path $RepoRoot "qt-ui\qml"
$Dest = if ([System.IO.Path]::IsPathRooted($OutDir)) { $OutDir } else { Join-Path $RepoRoot $OutDir }
$Windeployqt = Join-Path $QtBinDir "windeployqt.exe"

if (-not (Test-Path $ExeSrc)) {
    throw "FontManagerQt.exe not found at $ExeSrc. Build qt-ui first."
}
if (-not (Test-Path $Windeployqt)) {
    throw "windeployqt.exe not found at $Windeployqt."
}

if (Test-Path $Dest) {
    Remove-Item $Dest -Recurse -Force
}
New-Item -ItemType Directory -Path $Dest -Force | Out-Null
Copy-Item $ExeSrc (Join-Path $Dest "FontManagerQt.exe") -Force
$LicenseSrc = Join-Path $RepoRoot "LICENSE"
if (Test-Path $LicenseSrc) {
    Copy-Item $LicenseSrc (Join-Path $Dest "LICENSE") -Force
}
$McpSrc = Join-Path $RepoRoot "mcp\index.mjs"
if (Test-Path $McpSrc) {
    $McpDestDir = Join-Path $Dest "mcp"
    New-Item -ItemType Directory -Path $McpDestDir -Force | Out-Null
    Copy-Item $McpSrc (Join-Path $McpDestDir "index.mjs") -Force
}

& $Windeployqt `
    --release `
    --qmldir $QmlDir `
    --no-translations `
    --no-compiler-runtime `
    --no-system-d3d-compiler `
    --no-system-dxc-compiler `
    --no-opengl-sw `
    (Join-Path $Dest "FontManagerQt.exe")
if ($LASTEXITCODE -ne 0) {
    throw "windeployqt.exe failed with exit code $LASTEXITCODE"
}

# Deploy app-local MSVC x64 CRT DLLs so clean Windows machines without VC++ Redist launch reliably
$CrtDir = $null
$RedistRoots = @()
if ($env:VCToolsRedistDir -and (Test-Path $env:VCToolsRedistDir)) {
    $RedistRoots += $env:VCToolsRedistDir
}
$VsWhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (Test-Path $VsWhere) {
    $vsInst = & $VsWhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null | Select-Object -First 1
    if ($vsInst) {
        $redistParent = Join-Path $vsInst "VC\Redist\MSVC"
        if (Test-Path $redistParent) {
            $RedistRoots += (Get-ChildItem $redistParent -Directory | Sort-Object Name -Descending | Select-Object -ExpandProperty FullName)
        }
    }
}
foreach ($fallbackVs in @(
    "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Redist\MSVC",
    "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Redist\MSVC",
    "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Redist\MSVC",
    "C:\Program Files\Microsoft Visual Studio\18\Enterprise\VC\Redist\MSVC"
)) {
    if (Test-Path $fallbackVs) {
        $RedistRoots += (Get-ChildItem $fallbackVs -Directory | Sort-Object Name -Descending | Select-Object -ExpandProperty FullName)
    }
}
foreach ($root in $RedistRoots) {
    $x64Dir = Join-Path $root "x64"
    if (Test-Path $x64Dir) {
        $hit = Get-ChildItem $x64Dir -Directory -Filter "Microsoft.VC*.CRT" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
        if ($hit -and (Test-Path (Join-Path $hit.FullName "vcruntime140.dll"))) {
            $CrtDir = $hit.FullName
            break
        }
    }
}
if (-not $CrtDir) {
    throw "Could not locate MSVC x64 CRT redistributable directory (vcruntime140.dll / msvcp140.dll)."
}
$CrtDlls = @("vcruntime140.dll", "vcruntime140_1.dll", "msvcp140.dll", "msvcp140_1.dll", "msvcp140_2.dll", "concrt140.dll")
foreach ($dll in $CrtDlls) {
    $src = Join-Path $CrtDir $dll
    if (Test-Path $src) {
        Copy-Item $src (Join-Path $Dest $dll) -Force
    }
}

# Prune unused Qt Quick Controls styles (app locks QQuickStyle::setStyle("Basic"))
# and unused QML modules / runtime shader compilers not imported by our QML.
$UnusedDlls = @(
    "Qt6QuickControls2Fusion*.dll",
    "Qt6QuickControls2Imagine*.dll",
    "Qt6QuickControls2Material*.dll",
    "Qt6QuickControls2Universal*.dll",
    "Qt6QuickControls2FluentWinUI3*.dll",
    "Qt6QuickControls2Windows*.dll",
    "Qt6QuickEffects*.dll",
    "Qt6QuickShapes*.dll",
    "dxcompiler.dll",
    "dxil.dll"
)
foreach ($pat in $UnusedDlls) {
    Get-ChildItem -Path $Dest -Filter $pat -ErrorAction SilentlyContinue | Remove-Item -Force
}

$UnusedQmlDirs = @(
    "qml\QtQuick\Controls\Fusion",
    "qml\QtQuick\Controls\Imagine",
    "qml\QtQuick\Controls\Material",
    "qml\QtQuick\Controls\Universal",
    "qml\QtQuick\Controls\FluentWinUI3",
    "qml\QtQuick\Controls\Windows",
    "qml\QtQuick\NativeStyle",
    "qml\QtQuick\Effects",
    "qml\QtQuick\Shapes",
    "qmltooling"
)
foreach ($rel in $UnusedQmlDirs) {
    $full = Join-Path $Dest $rel
    if (Test-Path $full) {
        Remove-Item $full -Recurse -Force
    }
}

# Remove Qt Creator IDE-only QML type metadata (*.qmltypes) — unused at runtime
Get-ChildItem -Path (Join-Path $Dest "qml") -Recurse -Filter "*.qmltypes" -File -ErrorAction SilentlyContinue | Remove-Item -Force

# Verify critical runtime files exist before succeeding
foreach ($req in @("FontManagerQt.exe", "Qt6Core.dll", "platforms\qwindows.dll", "vcruntime140.dll", "msvcp140.dll")) {
    if (-not (Test-Path (Join-Path $Dest $req))) {
        throw "Packaged output is missing required runtime file: $req"
    }
}

$TotalBytes = (Get-ChildItem $Dest -Recurse -File | Measure-Object -Property Length -Sum).Sum
$TotalMb = [math]::Round($TotalBytes / 1MB, 1)
Write-Host "Packaged slim FontManagerQt release to: $Dest ($TotalMb MB)"
