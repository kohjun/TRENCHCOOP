param(
    [string]$Godot = "Godot_v4.7.2-stable_win64_console.exe",
    [ValidateRange(1024,65534)][int]$Port = 19651
)
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Folder = "voice-$([guid]::NewGuid().ToString('N'))"
$Logs = Join-Path $Root ".shots/$Folder"
New-Item -Path $Logs -ItemType Directory -Force | Out-Null
$Engine = (Get-Command $Godot).Source
$Runs = foreach ($Seat in "host","one","two") {
    $Log = ".shots/$Folder/$Seat.log"
    $Arguments = @("--headless","--max-fps","60","--quit-after","2700","--log-file",$Log,
                   "tests/VoiceFlow.tscn","--",$Seat,$Port,$Folder)
    $Process = Start-Process -FilePath $Engine -WorkingDirectory $Root -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    [pscustomobject]@{ Process = $Process; Log = (Join-Path $Root $Log) }
}
$Failed = $false
foreach ($Run in $Runs) {
    $Run.Process.WaitForExit()
    $Contents = Get-Content -LiteralPath $Run.Log -Encoding utf8 -Raw
    Write-Output $Contents
    if ($Run.Process.ExitCode -ne 0 -or $Contents -notmatch '(?m)^PASS voice' -or $Contents -match 'ERROR:') { $Failed = $true }
}
if ($Failed) { throw "Voice flow failed. See $Logs" }
