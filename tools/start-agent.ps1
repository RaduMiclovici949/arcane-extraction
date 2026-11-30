#Requires -Version 7
param(
    [Parameter(Mandatory)]
    [ValidateSet('Claude', 'Codex')]
    [string]$Agent
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$expectedBranch = if ($Agent -eq 'Claude') { 'feature/update-0.3' } else { 'content/update-0.4' }
$workspace = Split-Path (Split-Path $repo -Parent) -Parent
$toolchain = Join-Path $workspace 'shared-toolchain'
$localBin = Join-Path $env:USERPROFILE '.local/bin'
$rtkBin = Join-Path $env:USERPROFILE 'bin'

Push-Location -LiteralPath $repo
try {
    $branch = git branch --show-current
    if ($LASTEXITCODE -ne 0 -or $branch -ne $expectedBranch) {
        throw "Open this launcher from the $expectedBranch worktree."
    }
    $env:PATH = "$toolchain;$localBin;$rtkBin;$env:PATH"
    $kickoff = Get-Content -Raw (Join-Path $repo "docs/coordination/KICKOFF_$($Agent.ToUpperInvariant()).md")
    if ($Agent -eq 'Claude') {
        & claude $kickoff
    } else {
        $serena = Get-Command serena.exe -ErrorAction SilentlyContinue
        $luau = Get-Command luau-lsp.exe -ErrorAction SilentlyContinue
        if ($serena -and $luau) {
            $command = 'mcp_servers.arcane_serena.command=' + ($serena.Source | ConvertTo-Json -Compress)
            $serverArgs = @('start-mcp-server','--context','codex','--project',$repo,'--agent-interface','tools',
                '--enable-web-dashboard','false','--enable-gui-log-window','false')
            $arguments = 'mcp_servers.arcane_serena.args=' + (ConvertTo-Json -InputObject $serverArgs -Compress)
            & codex -c $command -c $arguments $kickoff
        } else {
            Write-Warning 'Serena or luau-lsp unavailable. Use direct source navigation.'
            & codex $kickoff
        }
    }
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
