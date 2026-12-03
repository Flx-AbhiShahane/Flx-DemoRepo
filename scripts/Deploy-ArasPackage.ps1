
param(
    [Parameter(Mandatory = $true)]
    [string]$PackageFolder,

    [string]$Server = "http://localhost/Aras_38",
    [string]$Database = "Aras_38_OOTB",
    [string]$Username = "root",
    [string]$Release = "R38"
)

$ErrorActionPreference = "Stop"

# Repository root
$Root = Split-Path -Parent $PSScriptRoot
$Root = [System.IO.Path]::GetFullPath($Root)

# Validate package folder name
if ($PackageFolder -notmatch '^[A-Za-z0-9._-]+$' -or
    $PackageFolder -eq "." -or
    $PackageFolder -eq "..") {
    throw "Invalid package folder name: $PackageFolder"
}

# Resolve package directory
$PackagePath = [System.IO.Path]::GetFullPath(
    (Join-Path $Root $PackageFolder)
)

# Ensure package is directly inside repository root
$ExpectedPrefix = $Root.TrimEnd('\') + '\'

if (!$PackagePath.StartsWith(
    $ExpectedPrefix,
    [System.StringComparison]::OrdinalIgnoreCase
)) {
    throw "Package folder must be inside repository root."
}

# Aras utility location
$ConsoleUpgrade = "D:\Aras and Related Softwares\Latest_Import_Export_Utilities\ConsoleUpgrade\ConsoleUpgrade.exe"

# Manifest location
$Manifest = Join-Path $PackagePath "imports.mf"

# Manifest directory
$ManifestDirectory = $PackagePath

# Validate utility
if (!(Test-Path $ConsoleUpgrade -PathType Leaf)) {
    throw "ConsoleUpgrade.exe not found: $ConsoleUpgrade"
}

# Validate package folder
if (!(Test-Path $PackagePath -PathType Container)) {
    throw "Package folder not found: $PackagePath"
}

# Validate manifest
if (!(Test-Path $Manifest -PathType Leaf)) {
    throw "Manifest file not found: $Manifest"
}

# Get password securely from environment
$Password = $env:ARAS_PASSWORD

if ([string]::IsNullOrWhiteSpace($Password)) {
    throw "ARAS_PASSWORD is missing!"
}

Write-Host "Starting Aras package deployment..."
Write-Host "Selected package: $PackageFolder"
Write-Host "Manifest: $Manifest"

# ConsoleUpgrade arguments
$Arguments = @(
    "server=$Server"
    "database=$Database"
    "login=$Username"
    "password=$Password"
    "release=$Release"
    "mfFile=$Manifest"
    "dir=$ManifestDirectory"
    "import"
    "merge"
    "verbose"
    "log=$LogFile"
)

# Execute ConsoleUpgrade
& $ConsoleUpgrade @Arguments

$ExitCode = $LASTEXITCODE

if ($ExitCode -ne 0) {
    throw "Aras package deployment failed with exit code $ExitCode"
}

Write-Host "Aras package deployment completed successfully!"
