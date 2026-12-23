param([string]$OutputName = 'Windows')
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
foreach ($tool in 'swift','dotnet') {
    if (!(Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "Missing $tool. See README.md under Windows setup, then reopen the terminal."
    }
}
$out = Join-Path $PWD "dist/$OutputName"
$models = Join-Path $out 'tessdata'
New-Item $models -ItemType Directory -Force | Out-Null
$model = Join-Path $models 'eng.traineddata'
$hash = '7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2'
if (!(Test-Path $model) -or (Get-FileHash $model).Hash -ne $hash) {
    Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/eng.traineddata' -OutFile "$model.part"
    if ((Get-FileHash "$model.part").Hash -ne $hash) { throw 'English model checksum mismatch' }
    Move-Item "$model.part" $model -Force
}
# Swift's Clang importer needs both the MSVC and Windows SDK headers.
# Standalone Build Tools installations can be missed by automatic discovery.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (!$env:INCLUDE -and (Test-Path $vswhere)) {
    $vcvars = & $vswhere -products '*' -all -find 'VC\Auxiliary\Build\vcvars64.bat' | Select-Object -First 1
    if ($vcvars) {
        cmd.exe /d /c "call `"$vcvars`" >nul && set" | ForEach-Object {
            if ($_ -match '^(INCLUDE|LIB|LIBPATH|PATH|VCToolsInstallDir|WindowsSdkDir|WindowsSDKVersion)=(.*)$') {
                [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
            }
        }
    }
}
swift build --build-system native -c release --product Advisor
if ($LASTEXITCODE) { throw 'Swift advisor build failed' }
$bin = swift build --build-system native -c release --show-bin-path
if ($LASTEXITCODE) { throw 'Cannot locate Swift output' }
dotnet publish Windows/ARAMuse.csproj -c Release --self-contained true -o $out
if ($LASTEXITCODE) { throw 'Windows UI build failed' }
Copy-Item "$bin/Advisor.exe" $out -Force
$resources = Get-ChildItem $bin -Directory -Filter '*MayhemCore.resources'
if (!$resources) { throw "Missing Swift resources in $bin" }
foreach ($bundle in $resources) { Copy-Item $bundle.FullName $out -Recurse -Force }
New-Item "$out/Resources" -ItemType Directory -Force | Out-Null
Copy-Item Sources/MayhemCore/Resources/catalog.json,Sources/MayhemCore/Resources/riotgames.cer "$out/Resources" -Force
Copy-Item Windows/NOTICE.md $out -Force
Write-Host "Ready at $out/ARAMuse.exe"
