# One game process for an entire collection. No display, no worker pool.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('learn','review','observe','field')][string]$Mode,
    [Parameter(Mandatory)][string]$Output,
    [string]$Engine = $env:GODOT,
    [ValidateRange(1,1000)][int]$Rounds = 32,
    [int]$First = 7459011,
    [ValidateRange(1,6)][int]$FieldStart = 1,
    [ValidateRange(0,100000)][int]$MaxGroups = 0,
    [switch]$Contact,
    [string]$Maps = 'freight,moscow,west,crossing,lake,basin,plains,four_lakes',
    [string]$Seeds = '-1,270101',
    [ValidateRange(1,9000)][int]$Steps = 9000,
    [string]$Project = 'godot',
    [string]$Values = (Join-Path $PSScriptRoot 'continuation.json')
)
$ErrorActionPreference='Stop'
if (-not $Engine) { $Engine='work/engine/Godot_v4.5.1-stable_win64.exe' }
# Use the engine itself, so the process limit also covers a console build.
$original=(Resolve-Path -LiteralPath $Engine).Path
$binary=$original -replace '_console\.exe$','.exe'
if (-not (Test-Path -LiteralPath $binary)) { throw "Cannot find game executable $binary" }
$projectDir=(Resolve-Path -LiteralPath $Project).Path
if ($Seeds -notmatch '^-?\d+(,-?\d+)*$' -or $Maps -notmatch '^[a-z_]+(,[a-z_]+)*$') { throw 'Invalid seeds or maps' }
$folder=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($Output)).FullName
$log=Join-Path $folder "$Mode.log"
if (Test-Path -LiteralPath $log) { throw "Use a fresh folder, this run already has a log in $folder" }
$guard=$null
$p=$null
$heartbeat=Join-Path $folder ('.owner-' + [guid]::NewGuid().ToString('N'))
try {
    # Node's historical collections use this same file. Holding an
    # exclusive handle prevents both entry points running at once.
    $lockPath=Join-Path $PSScriptRoot '.simulation.lock'
    try {
        $guard=[IO.FileStream]::new($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,
            [IO.FileShare]::None,1,[IO.FileOptions]::DeleteOnClose)
    } catch [IO.IOException] {
        throw 'Another infantry collection is active or the folder cannot be locked'
    }
    if ($Mode -eq 'learn') {
        $file=Join-Path $PSScriptRoot 'learn.gd'
        $goal=Join-Path $folder 'value.json'
        if ([IO.Path]::GetFullPath($Values) -ne $goal) { Copy-Item -LiteralPath $Values -Destination $goal }
        $job=@($folder,$First,$Rounds,420,'train')
        if ($Contact) { $job+='--contact' }
        if ($MaxGroups) { $job+="--groups=$MaxGroups" }
    } elseif ($Mode -eq 'field') {
        if (-not $PSBoundParameters.ContainsKey('Rounds')) { $Rounds=1 }
        if ($FieldStart+$Rounds -gt 7) { throw 'Select a range within rounds 1 to 6' }
        $file=Join-Path $PSScriptRoot 'field_learn.gd'
        $job=@((Join-Path $folder 'field.jsonl'),$FieldStart,$Rounds,4500)
    } else {
        $file=Join-Path $PSScriptRoot $(if ($Mode -eq 'review') { 'trained.gd' } else { 'participation.gd' })
        $job=@($Maps,$Seeds,$Steps,4500)
    }
    $options=@('--headless','--single-threaded-scene','--path',$projectDir,'--log-file',$log,'--script',$file,'--') + $job + @('--sim-serial',"--heartbeat=$heartbeat")
    $arguments=foreach ($item in $options) { '"' + ([string]$item).Replace('\','/') + '"' }
    [IO.File]::WriteAllText($heartbeat,[string]$PID)
    $p=Start-Process -FilePath $binary -ArgumentList $arguments -WindowStyle Hidden -PassThru
    if (-not $p.HasExited) {
        $p.PriorityClass='Idle'
        $available=$p.ProcessorAffinity.ToInt64()
        $p.ProcessorAffinity=[IntPtr]($available -band (-$available))
    }
    while (-not $p.WaitForExit(5000)) {
        [IO.File]::SetLastWriteTimeUtc($heartbeat,[datetime]::UtcNow)
        if (Test-Path -LiteralPath $log) {
            $tail=Get-Content -LiteralPath $log -Encoding UTF8 -Tail 8
            if ($tail -match '^(SCRIPT )?ERROR:') { throw "Simulation error, see $log" }
        }
    }
    if ($p.ExitCode -ne 0 -or (Select-String -LiteralPath $log -Pattern '^(SCRIPT )?ERROR:' -Quiet)) {
        throw "Simulation failed, see $log"
    }
    if ($Mode -eq 'learn') {
        $rows=Join-Path $folder 'train.jsonl'
        if (-not (Test-Path -LiteralPath $rows) -or (Get-Item -LiteralPath $rows).Length -eq 0) { throw 'Empty training set' }
    } elseif ($Mode -eq 'field') {
        $expected=$Rounds*8
        $data=Join-Path $folder 'field.jsonl'
        if (@(Select-String -LiteralPath $log -Pattern '^FIELD ').Count -ne $expected -or
            [IO.File]::ReadAllLines($data).Length -ne $expected) { throw 'Incomplete field collection' }
    } else {
        $expected=$Maps.Split(',').Length * $Seeds.Split(',').Length
        if (@(Select-String -LiteralPath $log -Pattern '^DATA ').Count -ne $expected) { throw 'Incomplete match collection' }
    }
    Write-Output $log
} finally {
    if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
    if ($p) { $p.Dispose() }
    if ($guard) { $guard.Dispose() }
    if (Test-Path -LiteralPath $heartbeat) { Remove-Item -LiteralPath $heartbeat }
}
