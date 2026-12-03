param(
    [string]$Server = "http://localhost/Aras_38",
    [string]$Database = "Aras_38_OOTB",
    [string]$Username = "root",
    [string]$Release = "R38"
)

$ErrorActionPreference = "Stop"

# Repository root
$Root = Split-Path -Parent $PSScriptRoot

# Aras utility location
$ConsoleUpgrade = "D:\Aras and Related Softwares\Aras_28\Aras28\PackageImportExportUtilities\ConsoleUpgrade\ConsoleUpgrade.exe"

# Manifest location
$Manifest = Join-Path $Root `
    "E:\Watlow\Git\Flx-DemoRepo\Abhishek_Shahane_BV_1\imports.mf"

# Validate utility
if (!(Test-Path $ConsoleUpgrade)) {
    throw "ConsoleUpgrade.exe not found!"
}

# Validate manifest
if (!(Test-Path $Manifest)) {
    throw "Manifest file not found!"
}

# Get password securely from environment
$Password = $env:ARAS_PASSWORD

if ([string]::IsNullOrWhiteSpace($Password)) {
    throw "ARAS_PASSWORD is missing!"
}

Write-Host "Starting Aras package deployment..."

$Arguments = @(
    "server=$Server"
    "database=$Database"
    "login=$Username"
    "password=$Password"
    "release=$Release"
    "mfFile=$Manifest"
    "import"
)

& $ConsoleUpgrade @Arguments

if ($LASTEXITCODE -ne 0) {
    throw "Aras package deployment failed!"
}

Write-Host "Aras package deployment completed!"
