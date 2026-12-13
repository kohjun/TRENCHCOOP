param([string]$Godot = "Godot_v4.7.2-stable_win64_console.exe", [int]$Port = 19671, [string]$Resolution = "1600x900")
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Directory = "guest-$([guid]::NewGuid().ToString('N'))"
$Output = Join-Path $Root ".shots/$Directory"
New-Item -Path $Output -ItemType Directory -Force | Out-Null
$Engine = (Get-Command $Godot).Source
$Runs = foreach ($Seat in "host","peer","guest") {
    $Log = ".shots/$Directory/$Seat.log"
    $Arguments = @("--max-fps","60","--quit-after","4000","--log-file",$Log)
    if ($Seat -eq "guest") {
        $Arguments += @("--resolution",$Resolution)
    } else {
        $Arguments += @("--headless")
    }
    $Arguments += @("tests/GuestFlow.tscn","--","--profile-test",$Seat,$Port,$Directory)
    $Process = Start-Process -FilePath $Engine -WorkingDirectory $Root -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    [pscustomobject]@{ Process = $Process; Log = (Join-Path $Root $Log) }
}
$Failed = $false
foreach ($Run in $Runs) {
    $Run.Process.WaitForExit()
    $Contents = Get-Content -LiteralPath $Run.Log -Encoding utf8 -Raw
    Write-Output $Contents
    if ($Run.Process.ExitCode -ne 0 -or $Contents -notmatch '(?m)^PASS UI' -or $Contents -match 'ERROR:') { $Failed = $true }
}
Write-Output "Guest flow captures and logs in $Output"
if ($Failed) { throw "Guest flow failed" }
