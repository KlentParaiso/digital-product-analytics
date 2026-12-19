# Deserialize the TMDL semantic model with Microsoft's AMO TmdlSerializer (structure/syntax check, not DAX).
# Usage (Windows PowerShell 5.1): powershell -ExecutionPolicy Bypass -File dashboard\validate_tmdl.ps1
param([string]$ModelPath = (Join-Path $PSScriptRoot "DigitalProductAnalytics.SemanticModel\definition"))
$ErrorActionPreference = "Stop"
$cache = Join-Path $env:LOCALAPPDATA "amo_tmdl"
if (-not (Test-Path (Join-Path $cache "lib"))) {
    New-Item -ItemType Directory -Force $cache | Out-Null
    Invoke-WebRequest "https://www.nuget.org/api/v2/package/Microsoft.AnalysisServices.retail.amd64" -OutFile (Join-Path $cache "amo.zip")
    Expand-Archive (Join-Path $cache "amo.zip") $cache -Force
}
$lib = Get-ChildItem (Join-Path $cache "lib") -Directory | Sort-Object Name | Select-Object -Last 1
Get-ChildItem $lib.FullName -Filter "*.dll" | ForEach-Object { try { Add-Type -Path $_.FullName } catch { } }
$db = [Microsoft.AnalysisServices.Tabular.TmdlSerializer]::DeserializeDatabaseFromFolder($ModelPath)
$m = $db.Model
$measures = ($m.Tables | ForEach-Object { $_.Measures.Count } | Measure-Object -Sum).Sum
"TMDL OK ($($lib.Name)): $($m.Tables.Count) tables, $measures measures, $($m.Relationships.Count) relationships, " +
"$($m.Expressions.Count) parameter(s)"
