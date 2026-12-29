
param(
    [Parameter(Mandatory = $true)]
    [string]$PackageFolder,

    [Parameter(Mandatory = $false)]
    [string]$RollbackBackup
)

$ErrorActionPreference = "Stop"

# ------------------------------------------------
# STEP 1: Validate package and resolve paths
# ------------------------------------------------

if ($PackageFolder -notmatch '^[A-Za-z0-9._-]+$' -or
    $PackageFolder -eq "." -or
    $PackageFolder -eq "..") {

    throw "Invalid package folder name: $PackageFolder"
}

$Root = [System.IO.Path]::GetFullPath(
    (Split-Path -Parent $PSScriptRoot)
)

$SourceRoot = [System.IO.Path]::GetFullPath(
    (Join-Path $Root "$PackageFolder\code-tree")
)

$TargetRoot = [System.IO.Path]::GetFullPath(
    $env:ARAS_CODETREE_ROOT
)

if (!(Test-Path -LiteralPath $TargetRoot -PathType Container)) {
    throw "Aras Code Tree destination does not exist: $TargetRoot"
}

if (!(Test-Path -LiteralPath $SourceRoot -PathType Container)) {
    Write-Host "No Code Tree changes found. Skipping."
    exit 0
}

# ------------------------------------------------
# STEP 2: Read developer files
# ------------------------------------------------

$Files = @(Get-ChildItem -LiteralPath $SourceRoot -File -Recurse)

if ($Files.Count -eq 0) {
    Write-Host "Code Tree folder is empty. Skipping."
    exit 0
}

# Reject reparse-point files and directories.
$AllEntries = @(
    Get-ChildItem -LiteralPath $SourceRoot -Force -Recurse
)

foreach ($Entry in $AllEntries) {

    if (($Entry.Attributes -band
        [System.IO.FileAttributes]::ReparsePoint) -ne 0) {

        throw "Reparse points are not allowed: $($Entry.FullName)"
    }
}

# ------------------------------------------------
# STEP 3: Resolve deployment destinations
# ------------------------------------------------

$DeploymentItems = @()
$UsedDestinations = @{}

$TargetPrefix = $TargetRoot.TrimEnd('\') + '\'

Write-Host "Resolving Code Tree deployment destinations..."

foreach ($File in $Files) {

    $RelativeSourcePath = $File.FullName.Substring(
        $SourceRoot.TrimEnd('\').Length
    ).TrimStart('\')

    # ------------------------------------------------
    # CASE A: Flat file - locate existing file by name
    # ------------------------------------------------

    if ($RelativeSourcePath -notmatch '[\\/]') {

        Write-Host "Searching existing Aras file: $($File.Name)"

        $Matches = @(
            Get-ChildItem `
                -LiteralPath $TargetRoot `
                -File `
                -Recurse `
                -Filter $File.Name `
                -ErrorAction Stop |
            Where-Object {
                $_.Name -ceq $File.Name
            }
        )

        if ($Matches.Count -eq 0) {
            throw @"
Existing file not found in Aras Code Tree: $($File.Name)

For new or custom files, developer must provide
the correct relative folder structure inside code-tree.
"@
        }

        if ($Matches.Count -gt 1) {
            throw @"
Multiple files found with the name: $($File.Name)

Deployment stopped to prevent updating the wrong file.
Developer must provide the exact relative folder structure.
"@
        }

        $Destination = [System.IO.Path]::GetFullPath(
            $Matches[0].FullName
        )

        Write-Host "Existing file located: $Destination"
    }

    # ------------------------------------------------
    # CASE B: Nested file - preserve supplied structure
    # ------------------------------------------------

    else {

        if ([System.IO.Path]::IsPathRooted($RelativeSourcePath) -or
            $RelativeSourcePath -match '(^|[\\/])\.\.([\\/]|$)') {

            throw "Invalid source relative path: $RelativeSourcePath"
        }

        $Destination = [System.IO.Path]::GetFullPath(
            (Join-Path $TargetRoot $RelativeSourcePath)
        )

        Write-Host "Using developer folder structure: $RelativeSourcePath"
    }

    # ------------------------------------------------
    # Validate destination is inside Aras root
    # ------------------------------------------------

    if (!$Destination.StartsWith(
        $TargetPrefix,
        [System.StringComparison]::OrdinalIgnoreCase
    )) {
        throw "Destination outside Aras Code Tree: $Destination"
    }

    if (Test-Path -LiteralPath $Destination -PathType Container) {
        throw "Destination is a directory, not a file: $Destination"
    }

    # Reject reparse points in existing destination path.
    $CurrentPath = Split-Path -Parent $Destination

    while ($CurrentPath -and
        $CurrentPath.StartsWith(
            $TargetPrefix,
            [System.StringComparison]::OrdinalIgnoreCase
        )) {

        if (Test-Path -LiteralPath $CurrentPath) {

            $DirectoryItem = Get-Item -LiteralPath $CurrentPath -Force

            if (($DirectoryItem.Attributes -band
                [System.IO.FileAttributes]::ReparsePoint) -ne 0) {

                throw "Destination contains a reparse-point directory: $CurrentPath"
            }
        }

        $ParentPath = Split-Path -Parent $CurrentPath

        if ($ParentPath -eq $CurrentPath) {
            break
        }

        $CurrentPath = $ParentPath
    }

    $DestinationKey = $Destination.ToLowerInvariant()

    if ($UsedDestinations.ContainsKey($DestinationKey)) {
        throw "Multiple package files resolve to the same destination: $Destination"
    }

    $UsedDestinations[$DestinationKey] = $true

    $DeploymentItems += @{
        Source = $File.FullName
        Destination = $Destination
        RelativePath = $Destination.Substring(
            $TargetPrefix.Length
        )
    }
}

Write-Host "All deployment destinations validated."

# ------------------------------------------------
# STEP 4: Prepare backup
# ------------------------------------------------

if ($RollbackBackup) {

    $BackupRoot = [System.IO.Path]::GetFullPath(
        $RollbackBackup
    )

    if (Test-Path -LiteralPath $BackupRoot) {
        throw "Backup destination already exists: $BackupRoot"
    }

}
else {

    $BackupRoot = Join-Path `
        $Root `
        "deployment-backups\$(Get-Date -Format 'yyyyMMdd-HHmmss')-$PackageFolder"
}

New-Item -ItemType Directory -Path $BackupRoot -Force |
    Out-Null

$BackupFiles = Join-Path $BackupRoot "files"

New-Item -ItemType Directory -Path $BackupFiles -Force |
    Out-Null

$StateFile = Join-Path $BackupRoot "state.json"

$State = @()

# ------------------------------------------------
# STEP 5: Backup all existing destination files
# ------------------------------------------------

Write-Host "Creating Code Tree backup..."

foreach ($Item in $DeploymentItems) {

    $Destination = $Item.Destination

    $Existed = Test-Path -LiteralPath $Destination -PathType Leaf

    $Entry = @{
        RelativePath = $Item.RelativePath
        Existed = $Existed
    }

    if ($Existed) {

        $BackupFile = Join-Path `
            $BackupFiles $Item.RelativePath

        $BackupDirectory = Split-Path -Parent $BackupFile

        New-Item -ItemType Directory `
            -Path $BackupDirectory -Force |
            Out-Null

        Copy-Item -LiteralPath $Destination `
            -Destination $BackupFile

        Write-Host "Backed up: $($Item.RelativePath)"
    }

    $State += $Entry
}

# Save complete backup state before deployment.
$State | ConvertTo-Json -Depth 5 |
    Set-Content -LiteralPath $StateFile -Encoding UTF8

Write-Host "Backup completed: $BackupRoot"

# ------------------------------------------------
# STEP 6: Deploy Code Tree files
# ------------------------------------------------

try {

    Write-Host "----------------------------------------"
    Write-Host "Starting Aras Code Tree Deployment"
    Write-Host "----------------------------------------"

    foreach ($Item in $DeploymentItems) {

        $Destination = $Item.Destination

        $DestinationDirectory = Split-Path -Parent $Destination

        if (!(Test-Path -LiteralPath $DestinationDirectory)) {

            New-Item -ItemType Directory `
                -Path $DestinationDirectory -Force |
                Out-Null
        }

        Copy-Item -LiteralPath $Item.Source `
            -Destination $Destination -Force

        Write-Host "Deployed: $Destination"
    }

    Write-Host "----------------------------------------"
    Write-Host "Code Tree deployment successful!"
    Write-Host "Backup retained at: $BackupRoot"
    Write-Host "----------------------------------------"

}
catch {

    $DeploymentError = $_.Exception.Message

    Write-Host "Code Tree deployment failed."
    Write-Host "Starting automatic rollback..."

    $RollbackErrors = @()

    foreach ($Entry in $State) {

        $Destination = Join-Path `
            $TargetRoot $Entry.RelativePath

        try {

            if ($Entry.Existed) {

                $BackupFile = Join-Path `
                    $BackupFiles $Entry.RelativePath

                if (!(Test-Path -LiteralPath $BackupFile -PathType Leaf)) {
                    throw "Backup file missing: $($Entry.RelativePath)"
                }

                $DestinationDirectory = Split-Path -Parent $Destination

                New-Item -ItemType Directory `
                    -Path $DestinationDirectory -Force |
                    Out-Null

                Copy-Item -LiteralPath $BackupFile `
                    -Destination $Destination -Force

                Write-Host "Restored: $($Entry.RelativePath)"
            }
            else {

                if (Test-Path -LiteralPath $Destination -PathType Leaf) {

                    Remove-Item -LiteralPath $Destination -Force

                    Write-Host "Removed new file: $($Entry.RelativePath)"
                }
            }
        }
        catch {

            $RollbackErrors += $_.Exception.Message
        }
    }

    if ($RollbackErrors.Count -gt 0) {

        throw "Deployment failed: $DeploymentError. Rollback also encountered errors: $($RollbackErrors -join '; '). Backup retained at: $BackupRoot"
    }

    throw "Deployment failed. Automatic rollback completed successfully. Original error: $DeploymentError"
}
