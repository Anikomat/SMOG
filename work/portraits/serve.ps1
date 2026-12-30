param(
  [string]$Portable = 'C:\AI\ComfyUI\ComfyUI_windows_portable',
  [int]$Port = 8193,
  [switch]$Editor,
  [switch]$OpenInterface,
  [string]$Catalogue
)
$ErrorActionPreference = 'Stop'
$client = Join-Path $Portable 'python_embeded\python.exe'
if (-not (Test-Path -LiteralPath $client)) { throw 'Specify the portable ComfyUI directory' }
$opts = @('-s','-B','-X','utf8',(Join-Path $PSScriptRoot 'launch.py'),'--port',$Port)
if ($Editor) { $opts += '--editor' }
if ($OpenInterface) { $opts += '--open' }
if ($Catalogue) { $opts += @('--catalogue',$Catalogue) }
& $client @opts
if ($LASTEXITCODE -ne 0) { throw "Studio stopped with code $LASTEXITCODE" }
