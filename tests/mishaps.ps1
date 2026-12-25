param([string]$Godot = "Godot_v4.7.2-stable_win64_console.exe",[int]$Port = 36835)
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Engine = (Get-Command $Godot).Source
$Id = [guid]::NewGuid().ToString("N")
$Directory = ".shots/mishaps-$Id"
$Logs = New-Item -Path (Join-Path $Root $Directory) -ItemType Directory -Force
$Invitation = Join-Path $Root ".shots/tour-invite-$Id.txt"
Write-Output "MishapPeers loopback $Port logs $($Logs.FullName)"
$Players = foreach ($Seat in "host","guest2","guest3") {
    $Log = "$Directory/$Seat.log"
    $Options = @("--headless","--max-fps","60","--quit-after","5400","--log-file",$Log,
                 "tests/MishapPeers.tscn","--","3",$Seat,$Port,$Id)
    $Game = Start-Process -FilePath $Engine -WorkingDirectory $Root -WindowStyle Hidden -ArgumentList $Options -PassThru
    [pscustomobject]@{ Game=$Game; Seat=$Seat; Log=(Join-Path $Root $Log) }
}
$Failed = @()
foreach ($Player in $Players) {
    $Player.Game.WaitForExit()
    $Text = Get-Content -LiteralPath $Player.Log -Encoding utf8 -Raw
    Write-Output $Text
    if ($Player.Game.ExitCode -ne 0 -or $Text -notmatch "(?m)^PASS 3 $($Player.Seat)" -or
        $Text -match "ERROR:|^FAIL" -or $Text -notmatch "mask=7 saves=1 tumbles=0 earned=4 album=5") {
        $Failed += $Player.Seat
    }
}
if (Test-Path -LiteralPath $Invitation -PathType Leaf) { Remove-Item -LiteralPath $Invitation }
if ($Failed.Count) { throw "Failed seats $Failed. See $($Logs.FullName)" }
Write-Output "PASS MishapPeers 3 ENet processes"
