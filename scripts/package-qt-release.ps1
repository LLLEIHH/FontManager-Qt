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
$ExeSrc = Join-Path $RepoRoot (Join-Path $BuildDir "FontManagerQt.exe")
$QmlDir = Join-Path $RepoRoot "qt-ui\qml"
$Dest = Join-Path $RepoRoot $OutDir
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

$TotalBytes = (Get-ChildItem $Dest -Recurse -File | Measure-Object -Property Length -Sum).Sum
$TotalMb = [math]::Round($TotalBytes / 1MB, 1)
Write-Host "Packaged slim FontManagerQt release to: $Dest ($TotalMb MB)"
