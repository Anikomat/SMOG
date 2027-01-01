param(
    [Parameter(Mandatory=$true)][string]$Output,
    [string]$Source="godot",
    [ValidateSet("Trace","Full","Both")][string]$Mode="Trace",
    [string]$Stage="work/astra_cpu/scale/training/deployment/joint",
    [int]$Workers=2,
    [string]$Board="",
    [switch]$BoardOnly
)
$ErrorActionPreference="Stop"
& "$PSScriptRoot/stage_scale.ps1" -Source $Source -Output $Output -Workers $Workers
$py="$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe"
$opts=@()
if($Board){ $opts+=@("--board",$Board) }
if($BoardOnly){ $opts+="--board-only" }
& $py -X utf8 -u "$PSScriptRoot/frontage_check.py" $Output $Stage $Mode @opts
if($LASTEXITCODE){ throw "Frontage verification failed" }
