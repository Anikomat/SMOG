param(
 [ValidateSet("smoke","full","basic","gl","stress")][string]$Mode="smoke",
 [string]$Location
)
$ErrorActionPreference='Stop'
$bin=Join-Path $Location 'Play.exe'
if(-not (Test-Path -LiteralPath $bin -PathType Leaf)) {throw 'Missing Play.exe'}
$test=Join-Path $PSScriptRoot "qa-$Mode"
$homeDir=Join-Path $test 'profile'
$env:APPDATA=Join-Path $homeDir 'Roaming'
$env:LOCALAPPDATA=Join-Path $homeDir 'Local'
$env:USERPROFILE=$homeDir
$env:HOME=$homeDir
$env:NODE_PATH=''
$env:PATH=$env:SystemRoot+"\System32;"+$env:SystemRoot
foreach($f in @($test,$homeDir,$env:APPDATA,$env:LOCALAPPDATA)){
    [IO.Directory]::CreateDirectory($f)|Out-Null
}
$log=Join-Path $test 'run.log'
$opts=@('--log-file',('"'+$log+'"'),'--position','-3100,-2450','--disable-vsync','--max-fps','60')
if($Mode -eq 'smoke'){
    $opts+=@('--quit-after','135')
} else {
    $opts+=@('--quit-after','12000','--resolution','1280x800')
    if ($Mode -eq 'gl'){ $opts+=@('--rendering-method','gl_compatibility','--rendering-driver','opengl3') }
    $scriptPath=Join-Path $PSScriptRoot 'exercise.gd'
    $opts+=@('--script',('"'+$scriptPath+'"'),'--',('"'+$test+'"'))
    if ($Mode -eq 'full'){$opts+=@('custom','toggle')}else{$opts+=@('quick')}
    if ($Mode -eq 'stress'){$opts+=@('stress')}
}
$timer=[Diagnostics.Stopwatch]::StartNew()
$p=Start-Process -FilePath $bin -ArgumentList ($opts -join ' ') -WorkingDirectory $Location -WindowStyle Hidden -PassThru
if(-not $p.WaitForExit(220000)){ $p.Kill();throw 'QA timed out' }
$timer.Stop()
"Process exited $($p.ExitCode) in $([math]::Round($timer.Elapsed.TotalSeconds,2))s"
if(!(Test-Path -LiteralPath $log)){throw 'Missing QA log'}
$lines=Get-Content -LiteralPath $log
$lines|Select-Object -First 24 |ForEach-Object { $_.Substring(0,[Math]::Min(200,$_.Length)) }
if ($p.ExitCode -ne 0 -or ($lines -match '(ERROR:|WARNING:|SCRIPT ERROR|QA_FAIL)')){throw 'Issue in final export'}
if($Mode -ne 'smoke' -and !($lines -match 'QA_DONE issues=0')){throw 'Validation not started'}
if($Mode -eq 'smoke' -and !($lines -match 'FIELD3D active')){throw 'Missing 3D renderer'}
