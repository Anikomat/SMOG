param(
 [ValidateSet("smoke","full","basic","gl","stress","play","match","losses","losses-gl","ground","ground-gl","previous","large")][string]$Mode="smoke",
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
    if ($Mode -in @('gl','losses-gl','ground-gl')){ $opts+=@('--rendering-method','gl_compatibility','--rendering-driver','opengl3') }
    $scriptPath=Join-Path $PSScriptRoot 'exercise.gd'
    if ($Mode -in @('losses','losses-gl')){
        $scriptPath=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../godot/tests/field_losses.gd')).Path
        $opts=$opts -replace '^1280x800$','1440x900'
    }
    if ($Mode -in @('ground','ground-gl','previous')){
        $scriptPath=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../godot/tests/ground_detail.gd')).Path
        $opts=$opts -replace '^1280x800$','1440x900'
    }
    if ($Mode -eq 'play'){
        $scriptPath=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../godot/tests/field_orders.gd')).Path
        $opts=@('--log-file',('"'+$log+'"'),'--position','-3100,-2450','--disable-vsync','--max-fps','90','--quit-after','30000','--resolution','1440x900')
    }
    if ($Mode -eq 'match'){
        $opts=@('--log-file',('"'+$log+'"'),'--position','-3100,-2450','--disable-vsync','--max-fps','50','--resolution','1440x900')
    }
    $opts+=@('--script',('"'+$scriptPath+'"'),'--',('"'+$test+'"'))
    if ($Mode -eq 'full'){$opts+=@('custom','toggle')}else{$opts+=@('quick')}
    if ($Mode -eq 'match'){$opts+=@('finish','--map=freight')}
    if ($Mode -eq 'previous'){$opts+=@('--previous')}
    if ($Mode -eq 'large') {
        $opts+=@('custom','maximum')
        $opts=$opts -replace '^12000$','46000'
    }
    if ($Mode -eq 'stress'){$opts+=@('stress')}
    if ($Mode -in @('ground','ground-gl','previous')){$opts+=@('--capture','--output',('"'+$test+'"'))}
}
$timer=[Diagnostics.Stopwatch]::StartNew()
$p=Start-Process -FilePath $bin -ArgumentList ($opts -join ' ') -WorkingDirectory $Location -WindowStyle Hidden -PassThru
$timeout=if($Mode -eq 'match'){2010000}elseif($Mode -eq 'large'){620000}else{220000}
if(-not $p.WaitForExit($timeout)){ $p.Kill();throw 'QA timed out' }
$timer.Stop()
"Process exited $($p.ExitCode) in $([math]::Round($timer.Elapsed.TotalSeconds,2))s"
if(!(Test-Path -LiteralPath $log)){throw 'Missing QA log'}
$lines=Get-Content -LiteralPath $log
$lines|Select-Object -First 24 |ForEach-Object { $_.Substring(0,[Math]::Min(200,$_.Length)) }
if ($p.ExitCode -ne 0 -or ($lines -match '(ERROR:|WARNING:|SCRIPT ERROR|QA_FAIL)')){throw 'Issue in final export'}
if($Mode -eq 'play' -and !($lines -match 'FIELD ORDERS checks [0-9]+ failures 0')){throw 'Manual opening failed'}
if($Mode -in @('losses','losses-gl') -and !($lines -match 'FIELD LOSSES checks [1-9][0-9]+ failures 0')){throw 'Losses validation not completed'}
if($Mode -in @('ground','ground-gl','previous') -and !($lines -match 'GROUND checks [1-9][0-9]+ scenes 24 failures 0')){throw 'Ground validation not completed'}
if($Mode -notin @('smoke','play','losses','losses-gl','ground','ground-gl','previous') -and !($lines -match 'QA_DONE issues=0')){throw 'Validation not started'}
if($Mode -eq 'smoke' -and !($lines -match 'BRIEFING active')){throw 'Missing briefing room'}
