<#
.SYNOPSIS
    Build the custom-drawn native Win32/GDI+ self-extracting FontManager Setup EXE.
.DESCRIPTION
    1. Compiles qt-ui/installer/main.cpp (static /MT CRT, zero external DLLs) + resources + PerMonitorV2 manifest.
    2. Compiles qt-ui/installer/pack_payload.cpp.
    3. Packs dist/FontManagerQt-win-x64/ (excluding user data/ and 字体库/) with native Windows LZMS compression
       into dist/FontManager-2.9.3-Setup-x64.exe.
#>
param(
    [string]$Version = "2.9.3",
    [string]$PayloadDir = "dist\FontManagerQt-win-x64",
    [string]$OutFile = ""
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$InstDir = Join-Path $RepoRoot "qt-ui\installer"
$BuildDir = Join-Path $RepoRoot "qt-ui\build-installer"
$PayloadPath = Join-Path $RepoRoot $PayloadDir
if (-not $OutFile) {
    $OutFile = Join-Path $RepoRoot "dist\FontManager-$Version-Setup-x64.exe"
}

if (-not (Test-Path (Join-Path $PayloadPath "FontManagerQt.exe"))) {
    throw "FontManagerQt.exe not found in $PayloadPath. Build and sync qt-ui first."
}

# Sync latest mcp/index.mjs into payload dir so installed copy includes MCP server out-of-the-box
$McpSrc = Join-Path $RepoRoot "mcp\index.mjs"
if (Test-Path $McpSrc) {
    $McpDstDir = Join-Path $PayloadPath "mcp"
    New-Item -ItemType Directory -Path $McpDstDir -Force | Out-Null
    Copy-Item $McpSrc (Join-Path $McpDstDir "index.mjs") -Force
}

New-Item -ItemType Directory -Path $BuildDir -Force | Out-Null

$VcVars = @(
    "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat",
    "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat",
    "C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat",
    "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $VcVars) {
    throw "Could not find Visual Studio 2022 vcvars64.bat"
}

$StubExe = Join-Path $BuildDir "FontManagerSetupStub.exe"
$PackExe = Join-Path $BuildDir "pack_payload.exe"
$ResFile = Join-Path $BuildDir "installer.res"
$ManifestFile = Join-Path $InstDir "installer.manifest"
$RcFile = Join-Path $InstDir "installer.rc"
$MainCpp = Join-Path $InstDir "main.cpp"
$PackCpp = Join-Path $InstDir "pack_payload.cpp"

$bat = @"
@echo off
call "$VcVars"
if errorlevel 1 exit /b 1
rc.exe /nologo /fo "$ResFile" "$RcFile"
if errorlevel 1 exit /b 1
cl.exe /nologo /std:c++20 /O2 /MT /EHsc /utf-8 /DUNICODE /D_UNICODE "$MainCpp" "$ResFile" /Fo"$BuildDir\main.obj" /Fe"$StubExe" /link /SUBSYSTEM:WINDOWS /MANIFEST:EMBED /MANIFESTINPUT:"$ManifestFile" user32.lib gdi32.lib gdiplus.lib dwmapi.lib ole32.lib shell32.lib advapi32.lib cabinet.lib uuid.lib
if errorlevel 1 exit /b 1
cl.exe /nologo /std:c++20 /O2 /MT /EHsc /utf-8 "$PackCpp" /Fo"$BuildDir\pack_payload.obj" /Fe"$PackExe" /link /SUBSYSTEM:CONSOLE cabinet.lib
if errorlevel 1 exit /b 1
"$PackExe" "$StubExe" "$PayloadPath" "$OutFile"
if errorlevel 1 exit /b 1
"@

$BatPath = Join-Path $BuildDir "build_setup.bat"
[System.IO.File]::WriteAllText($BatPath, $bat, [System.Text.Encoding]::ASCII)

& cmd.exe /c "`"$BatPath`""
if ($LASTEXITCODE -ne 0) {
    throw "Installer build failed with exit code $LASTEXITCODE"
}

$fi = Get-Item $OutFile
Write-Host ""
Write-Host ("Built custom-drawn installer: {0} ({1:N2} MB)" -f $fi.FullName, ($fi.Length / 1MB))
