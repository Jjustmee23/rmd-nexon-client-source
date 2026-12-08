# Syncs this repo to %USERPROFILE%\rmdnexon_build on drive C: and runs the Flutter Windows release build there.
# Use this when the project lives on a network path (symlinks / Flutter plugins fail on UNC or mapped drives).
#
# Output (Flutter):  %USERPROFILE%\rmdnexon_build\flutter\build\windows\x64\runner\Release\rmd_nexon.exe
#
# Optional -Msi: builds a classic Windows Installer (.msi) via WiX under res\msi (same flow as CI).
# Optional -Prep (with -Msi or -MsiOnly): after the standard MSI, rebuild once with --prep-password and emit
# dist\rmdnexon-setup-x64prep.msi. The password must come from $env:RMD_PREP_MSI_PASSWORD; there is no default.
# Optional -SignThumbprint <sha1>: Authenticode-signs our own unsigned .exe/.dll files after the Flutter build
# and every MSI produced, with an RFC 3161 timestamp (Certum). The certificate must be in CurrentUser\My
# (Nexon: Certum cloud certificate via SimplySign Desktop; the private key never leaves Certum).
# Files already signed by another publisher, drivers (.sys/.cat/.inf) and usbmmidd_v2 are never touched.
# Requires: Visual Studio 2022 or Build Tools (MSBuild + C++ workload for CustomActions), NuGet CLI, Python.
# preprocess.py rewrites files under res/msi; run: git checkout -- res/msi after MSI experiments if needed.
param(
    [string]$Dest = (Join-Path $env:USERPROFILE "rmdnexon_build"),
    [switch]$Msi,
    [switch]$MsiOnly,
    [switch]$Prep,
    [string]$SignThumbprint = "",
    [string]$TimestampUrl = "http://time.certum.pl"
)

$ErrorActionPreference = "Stop"
$Src = $PSScriptRoot

function Get-SignToolPath {
    $cmd = Get-Command signtool -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $kits = "${env:ProgramFiles(x86)}\Windows Kits\10\bin"
    $found = Get-ChildItem -Path $kits -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match '\\x64\\' } | Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $found) { throw 'signtool.exe not found. Install the Windows 10/11 SDK.' }
    return $found.FullName
}

function Invoke-RmdnexonSign {
    param([string[]]$Files, [string]$Description = "")
    if (-not $SignThumbprint) { return }
    if (-not $Files -or $Files.Count -eq 0) { return }
    $cert = Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Thumbprint -eq $SignThumbprint.ToUpper() } | Select-Object -First 1
    if (-not $cert -or -not $cert.HasPrivateKey) {
        throw "Signing certificate $SignThumbprint not usable (not in CurrentUser\My or no private key). Is SimplySign Desktop connected?"
    }
    $signtool = Get-SignToolPath
    $signArgs = @('sign', '/sha1', $SignThumbprint, '/fd', 'sha256', '/tr', $TimestampUrl, '/td', 'sha256')
    if ($Description) { $signArgs += @('/d', $Description) }
    & $signtool @signArgs @Files
    if ($LASTEXITCODE -ne 0) { throw "signtool sign failed ($LASTEXITCODE)" }
    & $signtool verify /pa /q @Files
    if ($LASTEXITCODE -ne 0) { throw "signtool verify failed ($LASTEXITCODE)" }
    Write-Host "Signed and verified: $($Files.Count) file(s)"
}

function Get-RmdnexonUnsignedBinaries {
    param([string]$Dir)
    Get-ChildItem -Path $Dir -Recurse -File -Include *.exe, *.dll |
        Where-Object { $_.FullName -notmatch '\\usbmmidd_v2\\' } |
        Where-Object { (Get-AuthenticodeSignature -LiteralPath $_.FullName).Status -eq 'NotSigned' } |
        ForEach-Object { $_.FullName }
}

function Get-NuGetExePath {
    $cmd = Get-Command nuget -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $cached = Join-Path $env:TEMP "nuget-build-windows-c.exe"
    if (-not (Test-Path $cached)) {
        Write-Host "Download nuget.exe naar $cached ..."
        Invoke-WebRequest -Uri "https://dist.nuget.org/win-x86-commandline/latest/nuget.exe" -OutFile $cached -UseBasicParsing
    }
    return $cached
}

function Get-MsBuildPath {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
        $found = & $vswhere -latest -products * -requires Microsoft.Component.MSBuild -find "MSBuild\**\Bin\MSBuild.exe" 2>$null | Select-Object -First 1
        if ($found -and (Test-Path $found)) { return $found }
    }
    foreach ($c in @(
            "${env:ProgramFiles}\Microsoft Visual Studio\2022\Enterprise\MSBuild\Current\Bin\MSBuild.exe",
            "${env:ProgramFiles}\Microsoft Visual Studio\2022\Professional\MSBuild\Current\Bin\MSBuild.exe",
            "${env:ProgramFiles}\Microsoft Visual Studio\2022\Community\MSBuild\Current\Bin\MSBuild.exe",
            "${env:ProgramFiles(x86)}\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe"
        )) {
        if (Test-Path $c) { return $c }
    }
    return $null
}

function Invoke-RmdnexonMsiBuild {
    param(
        [string]$Root,
        [string]$SourceRoot = "",
        [string]$PrepPassword = "",
        [string]$MsiBaseName = "rmdnexon-setup-x64"
    )

    $release = Join-Path $Root "flutter\build\windows\x64\runner\Release"
    $pack = Join-Path $Root "rmd_nexon"
    if (-not (Test-Path (Join-Path $release "rmd_nexon.exe"))) {
        throw ('Geen Flutter Release-build. Eerst volledige build (zonder MsiOnly). Pad: ' + $release)
    }
    # Sign before the files are copied into the MSI, so the installed program carries the signature too.
    Invoke-RmdnexonSign -Files @(Get-RmdnexonUnsignedBinaries -Dir $release)

    Write-Host "Installatiemap voor MSI: $pack"
    if (Test-Path $pack) { Remove-Item -Recurse -Force $pack }
    New-Item -ItemType Directory -Path $pack -Force | Out-Null
    & robocopy $release $pack /E /NFL /NDL /NJH /NJS /NC /NS | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy Release -> rmd_nexon failed: $LASTEXITCODE" }

    # GNU AGPL-3.0: every installation carries the licence text and the notice about the modifications.
    foreach ($legal in @(@('LICENCE', 'LICENCE.txt'), @('NOTICE.md', 'NOTICE.md'))) {
        $from = Join-Path $Root $legal[0]
        if (-not (Test-Path -LiteralPath $from)) { throw "Missing $($legal[0]) in $Root; the installer must ship it." }
        Copy-Item -LiteralPath $from -Destination (Join-Path $pack $legal[1]) -Force
    }

    $usb = Join-Path $Root "usbmmidd_v2"
    if (Test-Path $usb) {
        Write-Host "Kopieer usbmmidd_v2 naar rmd_nexon ..."
        & robocopy $usb (Join-Path $pack "usbmmidd_v2") /E /NFL /NDL /NJH /NJS /NC /NS | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "robocopy usbmmidd failed" }
    }

    $msbuild = Get-MsBuildPath
    if (-not $msbuild) {
        throw 'MSBuild niet gevonden. Installeer VS 2022 Build Tools met workload Desktop development with C++.'
    }

    # preprocess.py append naar RustDesk.wxs/Regs.wxs; zonder refresh stapelt MsiOnly dubbele componenten.
    if ($SourceRoot) {
        $srcPkg = Join-Path $SourceRoot "res\msi\Package"
        $srcPre = Join-Path $SourceRoot "res\msi\preprocess.py"
        if (Test-Path $srcPkg) {
            $dstPkg = Join-Path $Root "res\msi\Package"
            Write-Host "WiX bron verversen: $srcPkg -> $dstPkg"
            & robocopy $srcPkg $dstPkg /E /NFL /NDL /NJH /NJS /NC /NS | Out-Null
            if ($LASTEXITCODE -ge 8) { throw "robocopy res\msi\Package failed: $LASTEXITCODE" }
        }
        if (Test-Path $srcPre) {
            Copy-Item -LiteralPath $srcPre -Destination (Join-Path $Root "res\msi\preprocess.py") -Force
        }
        $srcCaCpp = Join-Path $SourceRoot "res\msi\CustomActions\CustomActions.cpp"
        if (Test-Path $srcCaCpp) {
            Copy-Item -LiteralPath $srcCaCpp -Destination (Join-Path $Root "res\msi\CustomActions\CustomActions.cpp") -Force
        }
    }

    $msiDir = Join-Path $Root "res\msi"
    Push-Location $msiDir
    try {
        Write-Host "preprocess.py (WiX-componenten uit rmd_nexon) ..."
        if ($PrepPassword -ne "") {
            & python (Join-Path $msiDir "preprocess.py") --arp -d ../../rmd_nexon "--prep-password" $PrepPassword
        } else {
            & python (Join-Path $msiDir "preprocess.py") --arp -d ../../rmd_nexon
        }
        if ($LASTEXITCODE -ne 0) { throw "preprocess.py failed" }

        $sln = Join-Path $msiDir "msi.sln"
        Write-Host "MSBuild /t:Restore (WiX SDK packages) ..."
        & $msbuild $sln /t:Restore "-p:Configuration=Release" "-p:Platform=x64"
        if ($LASTEXITCODE -ne 0) { throw "MSBuild restore failed" }

        $nugetExe = Get-NuGetExePath
        $pkgDir = Join-Path $msiDir "packages"
        Write-Host "NuGet restore CustomActions (WixToolset.DUtil / WcaUtil) ..."
        & $nugetExe restore (Join-Path $msiDir "CustomActions\packages.config") -PackagesDirectory $pkgDir
        if ($LASTEXITCODE -ne 0) { throw "NuGet restore CustomActions failed" }

        Write-Host "MSBuild msi.sln ..."
        & $msbuild $sln "-p:Configuration=Release" "-p:Platform=x64" "/p:TargetVersion=Windows10" /m
        if ($LASTEXITCODE -ne 0) { throw "MSBuild failed" }
    } finally { Pop-Location }

    $msi = Get-ChildItem -Path $msiDir -Filter "Package.msi" -Recurse -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $msi) { throw "Package.msi niet gevonden onder $msiDir" }

    $outDir = Join-Path $Root "dist"
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    $outMsi = Join-Path $outDir ($MsiBaseName + ".msi")
    Invoke-RmdnexonSign -Files @($msi.FullName) -Description "RMD Nexon Solutions"
    Copy-Item -LiteralPath $msi.FullName -Destination $outMsi -Force
    $stampMsi = Join-Path $outDir ($MsiBaseName + "." + (Get-Date -Format "yyyyMMdd-HHmmss") + ".msi")
    Copy-Item -LiteralPath $msi.FullName -Destination $stampMsi -Force

    Write-Host ""
    Write-Host "MSI klaar (klassieke setup, dubbelklik / msiexec):"
    Write-Host $outMsi
    Write-Host "Kopie met tijdstempel (terugval / vergelijken):"
    Write-Host $stampMsi
    Write-Warning "preprocess.py past bestanden in res\msi aan. Herstel desnoods met: git checkout -- res/msi"
}

if (-not $env:VCPKG_ROOT) {
    Write-Warning "VCPKG_ROOT is not set. Set it before running, e.g.: `$env:VCPKG_ROOT = 'C:\path\to\vcpkg'"
}

if (-not $MsiOnly) {
    New-Item -ItemType Directory -Path $Dest -Force | Out-Null
    Write-Host "Sync $Src -> $Dest ..."
    $roboArgs = @(
        $Src, $Dest, "/E",
        "/XD", "target", "flutter\build", ".git", "flutter\windows\flutter\ephemeral",
        "/NFL", "/NDL", "/NJH", "/NJS", "/NC", "/NS"
    )
    & robocopy @roboArgs | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit $LASTEXITCODE" }

    Push-Location $Dest
    try {
        Push-Location (Join-Path $Dest "flutter")
        try {
            & flutter pub get
            if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed" }
        } finally { Pop-Location }

        & python (Join-Path $Dest "build.py") --flutter --skip-portable-pack
        if ($LASTEXITCODE -ne 0) { throw "build.py failed with exit $LASTEXITCODE" }
    } finally { Pop-Location }
}

if ($Msi -or $MsiOnly) {
    Invoke-RmdnexonMsiBuild -Root $Dest -SourceRoot $Src -PrepPassword "" -MsiBaseName "rmdnexon-setup-x64"
    if ($Prep) {
        if (-not $env:RMD_PREP_MSI_PASSWORD) { throw 'Prep-MSI: set RMD_PREP_MSI_PASSWORD first; there is no default password.' }
        $prepPw = $env:RMD_PREP_MSI_PASSWORD
        Write-Host "Prep-MSI: wachtwoord uit RMD_PREP_MSI_PASSWORD"
        Invoke-RmdnexonMsiBuild -Root $Dest -SourceRoot $Src -PrepPassword $prepPw -MsiBaseName "rmdnexon-setup-x64prep"
    }
} elseif ($Prep) {
    Write-Warning "-Prep heeft geen effect zonder -Msi of -MsiOnly. Voorbeeld: .\build-windows-c.ps1 -MsiOnly -Prep"
}

$exe = Join-Path $Dest "flutter\build\windows\x64\runner\Release\rmd_nexon.exe"
Write-Host ""
Write-Host "Flutter-build (map met exe + dlls):"
Write-Host $exe
