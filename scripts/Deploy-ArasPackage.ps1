
param(
    [Parameter(Mandatory = $true)]
    [string]$PackageFolder
)

$ErrorActionPreference = "Stop"

# ------------------------------------------------
# STEP 1: Read environment-specific configuration
# ------------------------------------------------

$Server   = $env:ARAS_SERVER
$Database = $env:ARAS_DATABASE
$Username = $env:ARAS_USERNAME
$Password = $env:ARAS_PASSWORD
$TargetRelease = $env:TARGET_RELEASE
$Description = $env:IMPORT_DESCRIPTION

# Validate configuration
$RequiredValues = @{
    "ARAS_SERVER"   = $Server
    "ARAS_DATABASE" = $Database
    "ARAS_USERNAME" = $Username
    "ARAS_PASSWORD" = $Password
    "TARGET_RELEASE" = $TargetRelease
    "IMPORT_DESCRIPTION" = $Description
}

foreach ($Key in $RequiredValues.Keys) {

    if ([string]::IsNullOrWhiteSpace($RequiredValues[$Key])) {
        throw "$Key environment variable is missing!"
    }
}

# ------------------------------------------------
# STEP 2: Resolve repository and package paths
# ------------------------------------------------

$Root = Split-Path -Parent $PSScriptRoot
$Root = [System.IO.Path]::GetFullPath($Root)

# Validate package folder name
if ($PackageFolder -notmatch '^[A-Za-z0-9._-]+$' -or
    $PackageFolder -eq "." -or
    $PackageFolder -eq "..") {

    throw "Invalid package folder name: $PackageFolder"
}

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

# ------------------------------------------------
# STEP 3: Aras Console Upgrade configuration
# ------------------------------------------------

$ConsoleUpgrade = "D:\Aras Versions and Related Softwares\Latest_Import_Export_Utilities\ConsoleUpgrade\ConsoleUpgrade.exe"

$Manifest = Join-Path $PackagePath "imports.mf"

$ManifestDirectory = $PackagePath

# ------------------------------------------------
# STEP 4: Validate files
# ------------------------------------------------

if (!(Test-Path $ConsoleUpgrade -PathType Leaf)) {
    throw "ConsoleUpgrade.exe not found: $ConsoleUpgrade"
}

if (!(Test-Path $PackagePath -PathType Container)) {
    throw "Package folder not found: $PackagePath"
}

if (!(Test-Path $Manifest -PathType Leaf)) {
    throw "Manifest file not found: $Manifest"
}

# ------------------------------------------------
# STEP 5: Display deployment information
# ------------------------------------------------

Write-Host "----------------------------------------"
Write-Host "Starting Aras Package Deployment"
Write-Host "----------------------------------------"

Write-Host "Package       : $PackageFolder"
Write-Host "Environment   : $env:ARAS_DATABASE"
Write-Host "Server        : $Server"
Write-Host "Database      : $Database"
Write-Host "Username      : $Username"
Write-Host "Target Release : $TargetRelease"
Write-Host "Description   : $Description"
Write-Host "Manifest      : $Manifest"

# ------------------------------------------------
# STEP 6: Prepare ConsoleUpgrade arguments
# ------------------------------------------------

$Arguments = @(
    "server=$Server"
    "database=$Database"
    "login=$Username"
    "password=$Password"
    "targetRelease=$TargetRelease"
    "description=$Description"
    "mfFile=$Manifest"
    "dir=$ManifestDirectory"
    "import"
    "merge"
    "verbose"
)

# ------------------------------------------------
# STEP 7: Execute Aras deployment
# ------------------------------------------------

& $ConsoleUpgrade @Arguments

$ExitCode = $LASTEXITCODE

if ($ExitCode -ne 0) {
    throw "Aras package deployment failed with exit code $ExitCode"
}

Write-Host "----------------------------------------"
Write-Host "Aras package deployment successful!"
Write-Host "----------------------------------------"
