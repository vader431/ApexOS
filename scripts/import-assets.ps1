# ==============================================================================
# Apex OS: Windows PowerShell One-Click Asset Importer
# Path: scripts/import-assets.ps1
# ==============================================================================
[CmdletBinding()]
param()

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptDir
$PythonScript = Join-Path $ScriptDir "manage-branding-assets.py"

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host " Apex OS: Automated Visual Asset Importer" -ForegroundColor White
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "Workspace: $ProjectRoot" -ForegroundColor Gray

# Verify Python
$PythonCmd = "python"
if (-not (Get-Command "python" -ErrorAction SilentlyContinue)) {
    if (Get-Command "python3" -ErrorAction SilentlyContinue) {
        $PythonCmd = "python3"
    } else {
        Write-Error "Python 3 is required to run asset processing. Please ensure Python is installed and in your PATH."
        exit 1
    }
}

# Run Auto-Import
& $PythonCmd $PythonScript auto-import
