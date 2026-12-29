# Run from PowerShell with .\godot\tests\verify.ps1 -Tests air,order_checks,role_rewards
# Resolve the full inheritance chain *before* invoking Godot. A helper passed
# to --script can display an OS-level modal even when --headless is enabled.
[CmdletBinding()]
param(
    [string[]]$Tests = @("air","sorties","chassis","foot_mobility","march","order_checks","role_rewards","neural"),
    [string]$Prefix = "verify",
    [switch]$ResolveOnly
)

$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $project
function Resolve-FrontlineEntry([string]$Name) {
    if ($Name -notmatch '^[a-z0-9_]+$') { throw "Invalid test name $Name" }
    $entry = Join-Path $PSScriptRoot "$Name.gd"
    $path = $entry
    $seen = @{}
    while (-not $seen.ContainsKey($path)) {
        $seen[$path] = $true
        $source = Get-Content -LiteralPath $path -Encoding UTF8 -Raw
        if ($source -match '(?m)^extends\s+(SceneTree|MainLoop)\b') {
            return (Resolve-Path -LiteralPath $entry).Path
        }
        if ($source -notmatch '(?m)^extends\s+["'']res://([\w./-]+\.gd)["'']') { break }
        $path = Join-Path $project $Matches[1]
    }
    throw "Cannot run $Name directly. No SceneTree or MainLoop entry was found."
}

if ($Prefix -notmatch '^[a-z0-9_-]+$') { throw 'Invalid log prefix' }
$entries = foreach ($name in $Tests) {
    [pscustomobject]@{Name = $name; Path = Resolve-FrontlineEntry $name}
}
if ($ResolveOnly) { $entries; return }

$engine = Join-Path $root "work/engine/Godot_v4.5.1-stable_win64_console.exe"
$work = Join-Path $root "work/pixels"
$logs = Join-Path $work "logs"
$profileDir = Join-Path $work "profile"
[void][IO.Directory]::CreateDirectory($logs)
[void][IO.Directory]::CreateDirectory($profileDir)
$saveProfile = $env:APPDATA
$failed = @()
try {
    $env:APPDATA = $profileDir
    foreach ($entry in $entries) {
        $log = Join-Path $logs "$Prefix-$($entry.Name).log"
        $script = $entry.Path
        $arguments = @(
            '--path',('"{0}"' -f $project),'--headless','--log-file',('"{0}"' -f $log),
            '--script',('"{0}"' -f $script),'--max-fps','240','--quit-after','14400'
        )
        $proc = Start-Process -FilePath $engine -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput "$log.stdout" -RedirectStandardError "$log.stderr"
        $report = Get-Content -LiteralPath $log -Encoding UTF8
        $issues = $report | Select-String -Pattern '^SCRIPT ERROR|^ERROR|^FAIL |^SHADER ERROR|failures [1-9]'
        if ($proc.ExitCode -ne 0 -or $issues) {
            $failed += $entry.Name
            Write-Output "$($entry.Name) FAIL $log"
            if ($issues) { $issues | Select-Object -First 4 | ForEach-Object Line }
            else { Get-Content -LiteralPath "$log.stderr" -Encoding UTF8 -Tail 4 }
        } else {
            $last = [string]($report | Select-Object -Last 1)
            Write-Output "$($entry.Name) OK $($last.Substring(0,[Math]::Min(125,$last.Length)))"
        }
    }
} finally {
    $env:APPDATA = $saveProfile
}
if ($failed.Count) { throw "Failed tests $($failed -join ', ')" }
