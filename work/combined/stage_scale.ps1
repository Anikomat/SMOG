param(
    [Parameter(Mandatory=$true)][string]$Source,
    [Parameter(Mandatory=$true)][string]$Output,
    [int]$Workers=1
)
# Make an isolated headless training project. Copy top-level weights and
# junction only the large map/texture directories; these are read-only.
$ErrorActionPreference="Stop"
$sourcePath=(Resolve-Path -LiteralPath $Source).Path
if(Test-Path -LiteralPath $Output){ throw "Choose a new output directory." }
if($Workers -lt 1 -or $Workers -gt 16){ throw "Invalid worker count." }
$out=(New-Item -ItemType Directory -Path $Output).FullName
$game=Join-Path $out "project"
New-Item -ItemType Directory -Path "$game/assets","$game/.godot" | Out-Null
foreach($name in @("sim","tests","native","view","project.godot","main.tscn")){
    Copy-Item -LiteralPath (Join-Path $sourcePath $name) -Recurse -Destination $game
}
Get-ChildItem -LiteralPath "$sourcePath/.godot" -File | Copy-Item -Destination "$game/.godot"
Get-ChildItem -LiteralPath "$sourcePath/assets" -File | Copy-Item -Destination "$game/assets"
foreach($dir in Get-ChildItem -LiteralPath "$sourcePath/assets" -Directory){
    $target=if ($dir.LinkType -eq "Junction") {$dir.Target} else {$dir.FullName}
    New-Item -ItemType Junction -Path "$game/assets/$($dir.Name)" -Target $target | Out-Null
}
Set-Content -LiteralPath "$out/workers.txt" -Value $Workers -Encoding ascii
$py="$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe"
@'
from pathlib import Path
import json,sys
p=Path(sys.argv[1])
def asset(name):
    return json.loads((p/"project"/"assets"/(name+".json")).read_text(encoding="utf-8-sig"))
baseline=asset("validated_ai")
baseline.update(formation=asset("formation_policy"),economy=asset("air_policy")["economy"])
(p/"baseline.json").write_text(json.dumps(baseline,allow_nan=False),encoding="utf-8")
'@ | & $py -X utf8 - $out
if($LASTEXITCODE){ throw "Checkpoint assembly failed." }
