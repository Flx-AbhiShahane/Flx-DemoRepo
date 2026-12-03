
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
$Manifest = Join-Path $Root "Abhishek_Shahane_BV_1\imports.mf"

# Manifest directory
$ManifestDirectory = Split-Path -Parent $Manifest

# Validate utility
if (!(Test-Path $ConsoleUpgrade)) {
    throw "ConsoleUpgrade.exe not found: $ConsoleUpgrade"
}

# Validate manifest
if (!(Test-Path $Manifest)) {
    throw "Manifest file not found: $Manifest"
}

# Validate manifest directory
if (!(Test-Path $ManifestDirectory)) {
    throw "Manifest directory not found: $ManifestDirectory"
}

# Get password securely from environment
$Password = $env:ARAS_PASSWORD

if ([string]::IsNullOrWhiteSpace($Password)) {
    throw "ARAS_PASSWORD is missing!"
}

Write-Host "Starting Aras package deployment..."
Write-Host "Manifest: $Manifest"
Write-Host "Manifest directory: $ManifestDirectory"

$Arguments = @(
    "server=$Server"
    "database=$Database"
    "login=$Username"
    "password=$Password"
    "release=$Release"
    "mfFile=$Manifest"
    "dir=$ManifestDirectory"
    "import"
)

# Execute ConsoleUpgrade
& $ConsoleUpgrade @Arguments

$ExitCode = $LASTEXITCODE

if ($ExitCode -ne 0) {
    throw "Aras package deployment failed with exit code $ExitCode"
}

Write-Host "Aras package deployment completed successfully!"
