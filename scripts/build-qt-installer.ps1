<#
.SYNOPSIS
    Build the custom-drawn native Win32/GDI+ self-extracting FontManager Setup EXE.
.DESCRIPTION
    1. Compiles qt-ui/installer/main.cpp (static /MT CRT, zero external DLLs) + resources + PerMonitorV2 manifest.
    2. Compiles qt-ui/installer/pack_payload.cpp.
    3. Packs dist/FontManagerQt-win-x64/ (excluding user data/ and 字体库/) with native Windows LZMS compression
       into dist/FontManager-1.0.4-Setup-x64.exe.
#>
param(
    [string]$Version = "1.0.4",
    [string]$PayloadDir = "dist\FontManagerQt-win-x64",
    [string]$OutFile = ""
)

$ErrorActionPreference = "Stop"
if ($Version -notmatch '^(\d+)\.(\d+)\.(\d+)$') {
    throw "Version must match X.Y.Z, got: $Version"
}
$VerMajor = $Matches[1]
$VerMinor = $Matches[2]
$VerPatch = $Matches[3]
$RepoRoot = Split-Path -Parent $PSScriptRoot
$InstDir = Join-Path $RepoRoot "qt-ui\installer"
$BuildDir = Join-Path $RepoRoot "qt-ui\build-installer"
$PayloadPath = if ([System.IO.Path]::IsPathRooted($PayloadDir)) { $PayloadDir } else { Join-Path $RepoRoot $PayloadDir }
if (-not $OutFile) {
    $OutFile = Join-Path $RepoRoot "dist\FontManager-$Version-Setup-x64.exe"
} elseif (-not [System.IO.Path]::IsPathRooted($OutFile)) {
    $OutFile = Join-Path $RepoRoot $OutFile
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

$HasMsvcInPath = (Get-Command cl.exe -ErrorAction SilentlyContinue) -and (Get-Command rc.exe -ErrorAction SilentlyContinue)
$VcVars = $null
if (-not $HasMsvcInPath) {
    $VsWhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $VsWhere) {
        $vsRoot = & $VsWhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null | Select-Object -First 1
        if ($vsRoot) {
            $cand = Join-Path $vsRoot "VC\Auxiliary\Build\vcvars64.bat"
            if (Test-Path $cand) { $VcVars = $cand }
        }
    }
    if (-not $VcVars) {
        $VcVars = @(
            "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat",
            "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat",
            "C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat",
            "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat",
            "C:\Program Files\Microsoft Visual Studio\18\Enterprise\VC\Auxiliary\Build\vcvars64.bat",
            "C:\Program Files\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
        ) | Where-Object { Test-Path $_ } | Select-Object -First 1
    }
    if (-not $VcVars) {
        throw "Could not find MSVC cl.exe/rc.exe in PATH or Visual Studio vcvars64.bat"
    }
}

$StubExe = Join-Path $BuildDir "FontManagerSetupStub.exe"
$PackExe = Join-Path $BuildDir "pack_payload.exe"
$ResFile = Join-Path $BuildDir "installer.res"
$ManifestFile = Join-Path $InstDir "installer.manifest"
$RcFile = Join-Path $InstDir "installer.rc"
$MainCpp = Join-Path $InstDir "main.cpp"
$PackCpp = Join-Path $InstDir "pack_payload.cpp"

$VcCallLine = if ($VcVars) { "call `"$VcVars`"`r`nif errorlevel 1 exit /b 1" } else { "rem MSVC already active in PATH" }

$bat = @"
@echo off
chcp 65001 >nul
$VcCallLine
rc.exe /nologo /d ZFM_VER_MAJOR=$VerMajor /d ZFM_VER_MINOR=$VerMinor /d ZFM_VER_PATCH=$VerPatch /d "ZFM_VERSION_STR=\"$Version\"" /fo "$ResFile" "$RcFile"
if errorlevel 1 exit /b 1
cl.exe /nologo /std:c++20 /O2 /MT /EHsc /utf-8 /DUNICODE /D_UNICODE /DZFM_VERSION_STR="\"$Version\"" "$MainCpp" "$ResFile" /Fo"$BuildDir\main.obj" /Fe"$StubExe" /link /SUBSYSTEM:WINDOWS /MANIFEST:EMBED /MANIFESTINPUT:"$ManifestFile" user32.lib gdi32.lib gdiplus.lib dwmapi.lib ole32.lib shell32.lib advapi32.lib cabinet.lib uuid.lib
if errorlevel 1 exit /b 1
cl.exe /nologo /std:c++20 /O2 /MT /EHsc /utf-8 "$PackCpp" /Fo"$BuildDir\pack_payload.obj" /Fe"$PackExe" /link /SUBSYSTEM:CONSOLE cabinet.lib
if errorlevel 1 exit /b 1
"$PackExe" "$StubExe" "$PayloadPath" "$OutFile"
if errorlevel 1 exit /b 1
"@

$BatPath = Join-Path $BuildDir "build_setup.bat"
[System.IO.File]::WriteAllText($BatPath, $bat, [System.Text.UTF8Encoding]::new($false))

& cmd.exe /c "call `"$BatPath`""
if ($LASTEXITCODE -ne 0) {
    throw "Installer build failed with exit code $LASTEXITCODE"
}

$fi = Get-Item $OutFile
Write-Host ""
Write-Host ("Built custom-drawn installer: {0} ({1:N2} MB)" -f $fi.FullName, ($fi.Length / 1MB))
