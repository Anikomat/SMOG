# Run from the project root, with Godot 4.5.1 in work/engine.
param([switch]$SummarizeOnly)
$ErrorActionPreference = "Stop"
$cases = Get-Content godot/assets/battlefields.json -Raw | ConvertFrom-Json
$folder = $PSScriptRoot
function Invoke-ReviewGame($log, $script, $options) {
    $target = Join-Path $folder "$log.log"
    & .\work\engine\Godot_v4.5.1-stable_win64_console.exe --headless --path godot --log-file $target --script "../work/balance_review/$script.gd" -- @options
    if ($LASTEXITCODE -ne 0) { throw "Godot failed for $log" }
}
if (!$SummarizeOnly) {
    Invoke-ReviewGame probes probes @()
    Invoke-ReviewGame duels duels @()
    Invoke-ReviewGame delay duels @("--delay")
    Invoke-ReviewGame defend duels @("--defend")
    Invoke-ReviewGame position position @()
    Invoke-ReviewGame mirror position @("--mirror")
    foreach ($map in $cases) { Invoke-ReviewGame $map.id match @($map.id) }
}
$matches = foreach ($map in $cases) {
    $line = Get-Content "$folder/$($map.id).log" -Tail 1
    if ($line -notlike 'RESULT *') { throw "Incomplete match $($map.id)" }
    $r = $line.Substring(7) | ConvertFrom-Json
    if ($r.map -ne $map.id -or $r.samples[-1][0] -ne $r.seconds) { throw "Invalid sample $($map.id)" }
    $r | Add-Member -NotePropertyName title -NotePropertyValue $map.title
    $r
}
$series = [ordered]@{}
foreach ($key in 'duels','delay','defend') {
    $rows = @(Get-Content "$folder/$key.log" | Where-Object { $_ -like 'DUEL *' } | ForEach-Object { ConvertFrom-Json -InputObject $_.Substring(5) -NoEnumerate })
    if ($rows.Count -ne @{duels=64;delay=16;defend=32}[$key]) { throw "Incomplete series $key" }
    $series[$key] = $rows
}
foreach ($key in 'position','mirror') {
    $rows = @(Get-Content "$folder/$key.log" | Where-Object { $_ -like 'POSITION *' } | ForEach-Object { ConvertFrom-Json -InputObject $_.Substring(9) -NoEnumerate })
    if ($rows.Count -ne 16) { throw "Incomplete series $key" }
    $series[$key] = $rows
}
$bundle = [ordered]@{revision=(git rev-parse --short HEAD);matches=$matches;series=$series}
$bundle | ConvertTo-Json -Depth 12 -Compress | Set-Content -LiteralPath (Join-Path $folder '对局样本.json') -Encoding utf8NoBOM
