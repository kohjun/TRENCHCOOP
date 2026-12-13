param([string]$Godot = "Godot_v4.7.2-stable_win64_console.exe", [int]$Port = 19271)
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Directory = "rooms-$([guid]::NewGuid().ToString('N'))"
$Output = Join-Path $Root ".shots/$Directory"
New-Item -Path $Output -ItemType Directory -Force | Out-Null
$Engine = (Get-Command $Godot).Source
$Runs = foreach ($Seat in "host","first","second","probe") {
    $Log = ".shots/$Directory/$Seat.log"
    $Arguments = @("--headless","--max-fps","60","--quit-after","2400","--log-file",$Log,
                   "tests/RoomFlow.tscn","--",$Seat,$Port,$Directory)
    $Process = Start-Process -FilePath $Engine -WorkingDirectory $Root -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    [pscustomobject]@{ Process = $Process; Log = (Join-Path $Root $Log) }
}
$Failed = $false
foreach ($Run in $Runs) {
    $Run.Process.WaitForExit()
    $Contents = Get-Content -LiteralPath $Run.Log -Encoding utf8 -Raw
    Write-Output $Contents
    if ($Run.Process.ExitCode -ne 0 -or $Contents -notmatch '(?m)^PASS ' -or $Contents -match 'ERROR:') { $Failed = $true }
}
if ($Failed) { throw "Room flow failed. See $Output" }
