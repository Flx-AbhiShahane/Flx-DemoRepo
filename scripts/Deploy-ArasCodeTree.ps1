
param(
    [Parameter(Mandatory = $true)]
    [string]$PackageFolder,

    [Parameter(Mandatory = $false)]
    [string]$RollbackBackup
)

$ErrorActionPreference = "Stop"

# ------------------------------------------------
# STEP 1: Resolve paths
# ------------------------------------------------

$Root = [System.IO.Path]::GetFullPath(
    (Split-Path -Parent $PSScriptRoot)
)

if ($PackageFolder -notmatch '^[A-Za-z0-9._-]+$' -or
    $PackageFolder -eq "." -or
    $PackageFolder -eq "..") {

    throw "Invalid package folder name: $PackageFolder"
}

$SourceRoot = [System.IO.Path]::GetFullPath(
    (Join-Path $Root "$PackageFolder\code-tree")
)

$TargetRoot = [System.IO.Path]::GetFullPath(
    $env:ARAS_CODETREE_ROOT
)

if (!(Test-Path $TargetRoot -PathType Container)) {
    throw "Aras Code Tree destination does not exist: $TargetRoot"
}

if (!(Test-Path $SourceRoot -PathType Container)) {
    Write-Host "No Code Tree changes found. Skipping."
    exit 0
}

# ------------------------------------------------
# STEP 2: Validate source files
# ------------------------------------------------

$Files = @(Get-ChildItem -LiteralPath $SourceRoot -File -Recurse)

if ($Files.Count -eq 0) {
    Write-Host "Code Tree folder is empty. Skipping."
    exit 0
}

# Prevent reparse-point traversal.
foreach ($File in $Files) {
    if (($File.Attributes -band
        [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Reparse points are not allowed: $($File.FullName)"
    }
}

# ------------------------------------------------
# STEP 3: Create deployment backup
# ------------------------------------------------

if ($RollbackBackup) {

    $BackupRoot = [System.IO.Path]::GetFullPath(
        $RollbackBackup
    )

    if (Test-Path $BackupRoot) {
        throw "Backup destination already exists: $BackupRoot"
    }

} else {

    $BackupRoot = Join-Path `
        $Root `
        "deployment-backups\$(Get-Date -Format 'yyyyMMdd-HHmmss')-$PackageFolder"
}

$BackupRoot = [System.IO.Path]::GetFullPath($BackupRoot)

New-Item -ItemType Directory -Path $BackupRoot -Force |
    Out-Null

$BackupFiles = Join-Path $BackupRoot "files"

New-Item -ItemType Directory -Path $BackupFiles -Force |
    Out-Null

$StateFile = Join-Path $BackupRoot "state.json"

$State = @()

# ------------------------------------------------
# STEP 4: Prepare backup before changing anything
# ------------------------------------------------

foreach ($File in $Files) {

    $RelativePath = $File.FullName.Substring(
        $SourceRoot.TrimEnd('\').Length
    ).TrimStart('\')

    if ([System.IO.Path]::IsPathRooted($RelativePath) -or
        $RelativePath -match '(^|[\\/])\.\.([\\/]|$)') {
        throw "Invalid relative path: $RelativePath"
    }

    $Destination = [System.IO.Path]::GetFullPath(
        (Join-Path $TargetRoot $RelativePath)
    )

    $Prefix = $TargetRoot.TrimEnd('\') + '\'

    if (!$Destination.StartsWith(
        $Prefix,
        [System.StringComparison]::OrdinalIgnoreCase
    )) {
        throw "Destination is outside Code Tree root."
    }

    $Existed = Test-Path -LiteralPath $Destination -PathType Leaf

    $Entry = @{
        RelativePath = $RelativePath
        Existed = $Existed
    }

    if ($Existed) {

        $BackupFile = Join-Path $BackupFiles $RelativePath

        $BackupDirectory = Split-Path -Parent $BackupFile

        New-Item -ItemType Directory `
            -Path $BackupDirectory -Force |
            Out-Null

        Copy-Item -LiteralPath $Destination `
            -Destination $BackupFile

    }

    $State += $Entry
}

# Save complete backup state before deployment.
$State | ConvertTo-Json -Depth 5 |
    Set-Content -LiteralPath $StateFile -Encoding UTF8

# ------------------------------------------------
# STEP 5: Deploy Code Tree files
# ------------------------------------------------

try {

    Write-Host "Starting Code Tree deployment..."

    foreach ($File in $Files) {

        $RelativePath = $File.FullName.Substring(
            $SourceRoot.TrimEnd('\').Length
        ).TrimStart('\')

        $Destination = Join-Path $TargetRoot $RelativePath

        $DestinationDirectory = Split-Path -Parent $Destination

        New-Item -ItemType Directory `
            -Path $DestinationDirectory -Force |
            Out-Null

        Copy-Item -LiteralPath $File.FullName `
            -Destination $Destination -Force

        Write-Host "Deployed: $RelativePath"
    }

    Write-Host "Code Tree deployment successful."
    Write-Host "Backup retained at: $BackupRoot"

}
catch {

    Write-Host "Code Tree deployment failed."
    Write-Host "Starting automatic rollback..."

    foreach ($Entry in @($State)) {

        $Destination = Join-Path `
            $TargetRoot $Entry.RelativePath

        if ($Entry.Existed) {

            $BackupFile = Join-Path `
                $BackupFiles $Entry.RelativePath

            if (Test-Path -LiteralPath $BackupFile) {

                Copy-Item -LiteralPath $BackupFile `
                    -Destination $Destination -Force
            }

        }
        else {

            if (Test-Path -LiteralPath $Destination) {
                Remove-Item -LiteralPath $Destination -Force
            }
        }
    }

    throw "Deployment failed. Code Tree rollback attempted. Original error: $($_.Exception.Message)"
}
