param(
[Parameter(Mandatory = $true)]
[string]$BackupPath
)

$ErrorActionPreference = "Stop"

$TargetRoot = [System.IO.Path]::GetFullPath(
$env:ARAS_CODETREE_ROOT
)

$BackupPath = [System.IO.Path]::GetFullPath($BackupPath)

$StateFile = Join-Path $BackupPath "state.json"
$BackupFiles = Join-Path $BackupPath "files"

if (!(Test-Path $StateFile -PathType Leaf)) {
throw "Rollback state file not found."
}

$State = Get-Content $StateFile -Raw |
ConvertFrom-Json

Write-Host "Starting Code Tree rollback..."

foreach ($Entry in @($State)) {

$RelativePath = [string]$Entry.RelativePath

if ([System.IO.Path]::IsPathRooted($RelativePath) -or
$RelativePath -match '(^|[\/])..([\/]|$)') {
throw "Invalid rollback path: $RelativePath"
}

$Destination = [System.IO.Path]::GetFullPath(
(Join-Path $TargetRoot $RelativePath)
)

$Prefix = $TargetRoot.TrimEnd('') + ''

if (!$Destination.StartsWith(
$Prefix,
[System.StringComparison]::OrdinalIgnoreCase
)) {
throw "Rollback destination outside Code Tree."
}

if ($Entry.Existed) {

$BackupFile = Join-Path $BackupFiles $RelativePath

if (!(Test-Path $BackupFile -PathType Leaf)) {
throw "Backup file missing: $RelativePath"
}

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

Write-Host "Code Tree rollback completed."
