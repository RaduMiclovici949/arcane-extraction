# Runs every automatic check locally, same as GitHub Actions (.github/workflows/checks.yml).
# Tool versions: rokit.toml. Other external inputs (type definitions): tools/pins.txt.
#
# Usage (from the project folder):
#   powershell -File tools/check.ps1                      # tools from PATH or ~/.rokit/bin
#   powershell -File tools/check.ps1 -ToolDir C:\tools    # look in this folder first
#
# Every tool found must report exactly the version pinned in rokit.toml, and the
# type definitions must match the pinned SHA-256, or the check fails.
# Note: the PyPI package also called "rokit" (Redirection Optimization Kit) is
# unrelated; the official Rokit is https://github.com/rojo-rbx/rokit.
param([string]$ToolDir = "")

$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

# ---- pins ----
$pins = @{}
foreach ($line in Get-Content "tools/pins.txt") {
	if ($line -match '^\s*([A-Z0-9_]+)=(.+)$') { $pins[$Matches[1]] = $Matches[2].Trim() }
}
$versions = @{}
foreach ($line in Get-Content "rokit.toml") {
	if ($line -match '^\s*([a-z\-]+)\s*=\s*"[^@"]+@([^"]+)"') { $versions[$Matches[1]] = $Matches[2] }
}

# ---- tools: -ToolDir, then PATH, then ~/.rokit/bin; version must match rokit.toml ----
function Find-Tool([string]$name) {
	$candidates = @()
	if ($ToolDir -ne "") { $candidates += (Join-Path $ToolDir "$name.exe"), (Join-Path $ToolDir $name) }
	$onPath = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
	if ($onPath) { $candidates += $onPath.Source }
	$rokitBin = Join-Path $HOME ".rokit/bin"
	$candidates += (Join-Path $rokitBin "$name.exe"), (Join-Path $rokitBin $name)
	foreach ($candidate in $candidates) {
		if (Test-Path $candidate -PathType Leaf) { return $candidate }
	}
	Write-Host "Missing tool '$name' (pinned $($versions[$name]) in rokit.toml)." -ForegroundColor Red
	Write-Host "Install the pinned tools with the official Rokit (rokit install) or pass -ToolDir." -ForegroundColor Red
	exit 1
}

$tools = @{}
foreach ($name in @("stylua", "selene", "rojo", "luau-lsp", "lune")) {
	$path = Find-Tool $name
	$reported = (& $path --version | Out-String).Trim()
	$expected = $versions[$name]
	if ($reported -notmatch "(^|\s)$([regex]::Escape($expected))$") {
		Write-Host "Wrong version of $name at ${path}: '$reported', rokit.toml pins $expected." -ForegroundColor Red
		exit 1
	}
	Write-Host "$name $expected ($path)"
	$tools[$name] = $path
}

# ---- pinned type definitions (cached by checksum, verified every run) ----
$defs = Join-Path $env:TEMP "luau-lsp-globalTypes-$($pins.LUAU_DEFS_SHA256).d.luau"
function Test-Defs { (Test-Path $defs) -and ((Get-FileHash $defs -Algorithm SHA256).Hash.ToLower() -eq $pins.LUAU_DEFS_SHA256) }
if (-not (Test-Defs)) {
	Invoke-WebRequest $pins.LUAU_DEFS_URL -OutFile $defs -UseBasicParsing
	if (-not (Test-Defs)) {
		Remove-Item $defs -Force
		Write-Host "Type definitions from $($pins.LUAU_DEFS_URL) do not match LUAU_DEFS_SHA256." -ForegroundColor Red
		exit 1
	}
}

# ---- checks ----
$failed = @()
function Step($name, [scriptblock]$body) {
	Write-Host "== $name" -ForegroundColor Cyan
	& $body
	Write-Host "   exit code $LASTEXITCODE"
	if ($LASTEXITCODE -ne 0) { $script:failed += $name }
}
Step "Format (StyLua)" { & $tools["stylua"] --check src tests }
Step "Lint (Selene)" { & $tools["selene"] src }
Step "Sourcemap (Rojo)" { & $tools["rojo"] sourcemap default.project.json -o sourcemap.json }
Step "Type check (luau-lsp)" { & $tools["luau-lsp"] analyze --sourcemap=sourcemap.json "--definitions=$defs" "--ignore=**/Packages/**" src }
Step "Unit tests (Lune)" { & $tools["lune"] run tests/run }
if ($failed.Count -gt 0) { Write-Host "FAILED: $($failed -join ', ')" -ForegroundColor Red; exit 1 }
Write-Host "All checks passed." -ForegroundColor Green
