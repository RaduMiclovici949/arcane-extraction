# Runs every automatic check locally, same as GitHub Actions (.github/workflows/checks.yml).
# Needs the tools from rokit.toml:  rokit self-install  (once), then  rokit install
# Usage (from the project folder):  powershell -File tools/check.ps1
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)
$failed = @()
function Step($name, [scriptblock]$body) {
	Write-Host "== $name" -ForegroundColor Cyan
	& $body
	if ($LASTEXITCODE -ne 0) { $script:failed += $name }
}
Step "Format (StyLua)" { stylua --check src tests }
Step "Lint (Selene)" { selene src }
Step "Sourcemap (Rojo)" { rojo sourcemap default.project.json -o sourcemap.json }
$defs = Join-Path $env:TEMP "globalTypes.d.luau"
if (-not (Test-Path $defs)) {
	Invoke-WebRequest "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -OutFile $defs
}
Step "Type check (luau-lsp)" { luau-lsp analyze --sourcemap=sourcemap.json "--definitions=$defs" "--ignore=src/server/Packages/**" src }
Step "Unit tests (Lune)" { lune run tests/run }
if ($failed.Count -gt 0) { Write-Host "FAILED: $($failed -join ', ')" -ForegroundColor Red; exit 1 }
Write-Host "All checks passed." -ForegroundColor Green
