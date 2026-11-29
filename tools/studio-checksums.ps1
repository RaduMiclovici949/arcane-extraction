param([switch]$List)
# Checksums every script in src/ with its Studio path (same algorithm as the Studio-side snippet).
$repo = Split-Path $PSScriptRoot -Parent
$roots = [ordered]@{ "src\shared" = "ReplicatedStorage.Shared"; "src\server" = "ServerScriptService.Server"; "src\client" = "StarterPlayer.StarterPlayerScripts.Client" }
$lines = @()
foreach ($r in $roots.Keys) {
  $base = Join-Path $repo $r
  Get-ChildItem $base -Recurse -Filter *.luau | ForEach-Object {
    $rel = $_.FullName.Substring($base.Length + 1) -replace '\\', '.' -replace '\.luau$', ''
    $rel = $rel -replace '(^|\.)init$', ''  # folder module (Config/Items/init.luau) = the folder's name in Studio
    if ($rel -match '^init\.(server|client)$') { $path = $roots[$r] } elseif ($rel -eq '') { $path = $roots[$r] } else { $path = "$($roots[$r]).$rel" }
    $t = [IO.File]::ReadAllText($_.FullName).Replace("`r`n", "`n"); $b = [Text.Encoding]::UTF8.GetBytes($t); [long]$s = 0
    foreach ($x in $b) { $s = ($s * 31 + $x) % 2147483647 }
    $lines += "$path=$($b.Length):$s"
  }
}
# Ordinal (byte) order, same as Luau's table.sort on the Studio side
[string[]]$sorted = $lines
[Array]::Sort($sorted, [StringComparer]::Ordinal)
$joined = [Text.Encoding]::UTF8.GetBytes(($sorted -join "`n")); [long]$total = 0
foreach ($x in $joined) { $total = ($total * 31 + $x) % 2147483647 }
"files=$($sorted.Count) total=$total"
if ($List) { $sorted }
