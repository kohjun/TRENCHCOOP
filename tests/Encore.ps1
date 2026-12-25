param([int]$Port=36751,[string]$Godot="Godot_v4.7.2-stable_win64_console.exe")
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Engine = (Get-Command $Godot).Source
$Id = [guid]::NewGuid().ToString("N")
$Invite = Join-Path $Root ".shots/tour-invite-$Id.txt"
New-Item -Path "$Root/.shots","$Root/.tmp" -ItemType Directory -Force | Out-Null
$Processes = foreach ($Seat in "host","guest2","guest3") {
    $Log = "$Root/.tmp/encore-$Seat.log"
    $Arguments = @("--headless","--max-fps","60","--quit-after","4800","--log-file",$Log,
        "tests/EncorePeers.tscn","--",3,$Seat,$Port,$Id)
    $Process = Start-Process -FilePath $Engine -WorkingDirectory $Root -WindowStyle Hidden -ArgumentList $Arguments -PassThru
    [pscustomobject]@{ Process=$Process; Log=$Log }
}
$Failed = @()
foreach ($Entry in $Processes) {
    $Entry.Process.WaitForExit()
    $Contents = Get-Content -Encoding utf8 -LiteralPath $Entry.Log -Raw
    Write-Output $Contents
    if ($Entry.Process.ExitCode -ne 0 -or $Contents -notmatch "(?m)^PASS 3 " -or $Contents -notmatch "LAUNDRY WIN" -or $Contents -match "ERROR:") {
        $Failed += $Entry.Log
    }
}
if (Test-Path -LiteralPath $Invite -PathType Leaf) {
    Remove-Item -LiteralPath $Invite
}
if ($Failed.Count) { throw "Encore failed in $($Failed -join ', ')" }
