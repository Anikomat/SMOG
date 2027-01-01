param(
    [Parameter(Mandatory=$true)][string]$Output,
    [string]$Source="godot",
    [string]$Deployment="work/astra_cpu/scale/training/deploy-merge"
)
$ErrorActionPreference="Stop"
if(Test-Path -LiteralPath $Output){throw "Choose a new output directory."}
& "$PSScriptRoot/../combined/stage_scale.ps1" -Source $Source -Output $Output -Workers 2
$assets=Join-Path $Output "project/assets"
if((Get-Item -LiteralPath $assets).LinkType){throw "An isolated asset directory is required."}
foreach($name in @("validated_ai.json","formation_policy.json","air_policy.json")){
    Copy-Item -LiteralPath (Join-Path $Deployment $name) -Destination $assets
}
$py="$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe"
@'
from pathlib import Path
import json,sys
root=Path(sys.argv[1])
def asset(name):
    return json.loads((root/"project/assets"/(name+".json")).read_text(encoding="utf-8-sig"))
baseline=asset("validated_ai")
assert baseline["schema"]=="combined1" and len(baseline["mission"])==3
baseline.update(formation=asset("formation_policy"),economy=asset("air_policy")["economy"])
(root/"baseline.json").write_text(json.dumps(baseline,allow_nan=False),encoding="utf-8")
'@ | & $py -X utf8 - $Output
if($LASTEXITCODE){throw "Unable to verify the active mission head."}
