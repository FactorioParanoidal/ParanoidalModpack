[CmdletBinding()]
Param(
    [Parameter(Position=0,Mandatory=$false,ValueFromRemainingArguments=$true)]
    [string[]]$BuildArguments
)

Write-Output "PowerShell $($PSVersionTable.PSEdition) version $($PSVersionTable.PSVersion)"

Set-StrictMode -Version 2.0; $ErrorActionPreference = "Stop"; $ConfirmPreference = "None"; trap { Write-Error $_ -ErrorAction Continue; exit 1 }

###########################################################################
# CONFIGURATION
###########################################################################

$BuildProjectFile = "$PSScriptRoot\.fallout\_build.csproj"
$TempDirectory = "$PSScriptRoot\.fallout\temp"
$DotNetDirectory = "$TempDirectory\dotnet-win"
$DotNetGlobalFile = "$PSScriptRoot\global.json"
$DotNetInstallUrl = "https://dot.net/v1/dotnet-install.ps1"
$DotNetChannel = "10.0"

$env:DOTNET_NOLOGO = 1

###########################################################################
# EXECUTION
###########################################################################

function ExecSafe([scriptblock] $cmd) {
    & $cmd
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}

function Get-CompatibleSdk([string] $exe) {
    if (!$exe -or !(Test-Path -LiteralPath $exe -PathType Leaf)) { return }
    try {
        $version = & $exe --version 2>$null
        if ($LASTEXITCODE -eq 0 -and $version -like "$DotNetChannel.*") { return $version }
    } catch { return }
}

Push-Location -LiteralPath $PSScriptRoot
try {
    $globalDotNet = Get-Command dotnet.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $sdk = if ($globalDotNet) { Get-CompatibleSdk $globalDotNet.Path }
    if ($sdk) {
        $env:DOTNET_EXE = $globalDotNet.Path
    } else {
        $env:DOTNET_EXE = "$DotNetDirectory\dotnet.exe"
        $env:PATH = "$DotNetDirectory;$env:PATH"
        $sdk = Get-CompatibleSdk $env:DOTNET_EXE
    }
    if (!$sdk) {
        $DotNetInstallFile = "$TempDirectory\dotnet-install.ps1"
        New-Item -ItemType Directory -Path $TempDirectory -Force | Out-Null
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        (New-Object System.Net.WebClient).DownloadFile($DotNetInstallUrl, $DotNetInstallFile)

        $installArgs = @('-Channel', $DotNetChannel)
        if (Test-Path -LiteralPath $DotNetGlobalFile) {
            $globalConfig = Get-Content -Raw -LiteralPath $DotNetGlobalFile | ConvertFrom-Json
            if ($globalConfig.PSObject.Properties['sdk'] -and $globalConfig.sdk.PSObject.Properties['version']) {
                $installArgs = @('-Version', $globalConfig.sdk.version)
            }
        }
        ExecSafe { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $DotNetInstallFile -InstallDir $DotNetDirectory -NoPath @installArgs }
        $sdk = Get-CompatibleSdk $env:DOTNET_EXE
        if (!$sdk) { throw "No compatible .NET $DotNetChannel SDK" }
    }

    Write-Output "Microsoft (R) .NET SDK version $sdk"
    ExecSafe { & $env:DOTNET_EXE build $BuildProjectFile /nodeReuse:false /p:UseSharedCompilation=false -nologo -clp:NoSummary --verbosity quiet }
    ExecSafe { & $env:DOTNET_EXE run --project $BuildProjectFile --no-build -- $BuildArguments }
} finally {
    Pop-Location
}
