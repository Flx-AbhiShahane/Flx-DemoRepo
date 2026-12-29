
param(
    [Parameter(Mandatory = $true)]
    [string]$BackupPath
)

$ErrorActionPreference = "Stop"

# ------------------------------------------------
# STEP 1: Resolve paths
# ------------------------------------------------

$TargetRoot = [System.IO.Path]::GetFullPath(
    $env:ARAS_CODETREE_ROOT
)

$BackupPath = [System.IO.Path]::GetFullPath(
    $BackupPath
)

if (!(Test-Path -LiteralPath $TargetRoot -PathType Container)) {
    throw "Aras Code Tree destination does not exist."
}

$StateFile = Join-Path $BackupPath "state.json"
$BackupFiles = Join-Path $BackupPath "files"

if (!(Test-Path -LiteralPath $StateFile -PathType Leaf)) {
    throw "Rollback state file not found."
}

if (!(Test-Path -LiteralPath $BackupFiles -PathType Container)) {
    throw "Rollback backup files directory not found."
}

$State = @(Get-Content -LiteralPath $StateFile -Raw |
    ConvertFrom-Json)

$TargetPrefix = $TargetRoot.TrimEnd('\') + '\'

# ------------------------------------------------
# STEP 2: Validate all rollback entries
# ------------------------------------------------

foreach ($Entry in $State) {

    $RelativePath = [string]$Entry.RelativePath

    if ([string]::IsNullOrWhiteSpace($RelativePath) -or
        [System.IO.Path]::IsPathRooted($RelativePath) -or
        $RelativePath -match '(^|[\\/])\.\.([\\/]|$)') {

        throw "Invalid rollback path: $RelativePath"
    }

    $Destination = [System.IO.Path]::GetFullPath(
        (Join-Path $TargetRoot $RelativePath)
    )

    if (!$Destination.StartsWith(
        $TargetPrefix,
        [System.StringComparison]::OrdinalIgnoreCase
    )) {
        throw "Rollback destination outside Code Tree: $Destination"
    }

    if ($Entry.Existed) {

        $BackupFile = Join-Path `
            $BackupFiles $RelativePath

        if (!(Test-Path -LiteralPath $BackupFile -PathType Leaf)) {
            throw "Backup file missing: $RelativePath"
        }
    }
}

# ------------------------------------------------
# STEP 3: Restore original files
# ------------------------------------------------

Write-Host "----------------------------------------"
Write-Host "Starting Aras Code Tree Rollback"
Write-Host "----------------------------------------"

foreach ($Entry in $State) {

    $RelativePath = [string]$Entry.RelativePath

    $Destination = Join-Path `
        $TargetRoot $RelativePath

    if ($Entry.Existed) {

        $BackupFile = Join-Path `
            $BackupFiles $RelativePath

        $Directory = Split-Path -Parent $Destination

        New-Item -ItemType Directory `
            -Path $Directory -Force |
            Out-Null

        Copy-Item -LiteralPath $BackupFile `
            -Destination $Destination -Force

        Write-Host "Restored: $RelativePath"
    }
    else {

        if (Test-Path -LiteralPath $Destination -PathType Leaf) {

            Remove-Item -LiteralPath $Destination -Force

            Write-Host "Removed newly created file: $RelativePath"
        }
    }
}

Write-Host "----------------------------------------"
Write-Host "Code Tree rollback completed successfully."
Write-Host "----------------------------------------"
