param(
    [string]$Source='work/astra_cpu/scale/captures',
    [string]$Output='outputs/SMOG-街道与建筑对照'
)
$ErrorActionPreference='Stop'
$Source=(Resolve-Path -LiteralPath $Source).Path
$urban='doors','market','office','crossing','kerb','parking','tracks','district'
$outside='yard','highway','junction','sidings','dirt','river'
$files=@()
foreach ($style in '3d','2d') {
    $suffix=if ($style -eq '3d') {''} else {'gl'}
    foreach ($stage in 'before','after') {
        $city=if ($stage -eq 'before') {'early'} else {'revised'}
        $ground=if ($stage -eq 'before') {'ground-initial'} else {'ground-done'}
        foreach ($name in ($urban+$outside)) {
            $from=if ($name -in $urban) {"$city$suffix/scale-$name.png"} else {"$ground$suffix/ground/$name.png"}
            $sourceFile=Join-Path $Source $from
            if (!(Test-Path -LiteralPath $sourceFile -PathType Leaf)) { throw "Missing: $sourceFile" }
            $files+=[pscustomobject]@{Source=$sourceFile;Destination="shots/$style/$name-$stage.png"}
        }
    }
}
foreach ($style in '3d','2d') {
    [void][IO.Directory]::CreateDirectory((Join-Path $Output "shots/$style"))
}
foreach ($file in $files) {
    Copy-Item -LiteralPath $file.Source -Destination (Join-Path $Output $file.Destination)
}
Copy-Item -LiteralPath "$PSScriptRoot/compare.html.in" -Destination (Join-Path $Output 'index.html')
Write-Output "$($files.Count) captures. $Output/index.html"
