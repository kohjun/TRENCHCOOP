param(
    [string]$Godot = "Godot_v4.7.2-stable_win64_console.exe",
    [ValidateSet(1, 3)][int[]]$Players = @(1, 3),
    [ValidateRange(1024, 65534)][int]$Port = 18823
)

$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Engine = (Get-Command $Godot).Source

foreach ($Count in $Players) {
    # Keep synthetic player records, invitations and logs away from user://.
    $RunId = [guid]::NewGuid().ToString("N")
    $Folder = ".shots/run-$RunId"
    $InvitePath = Join-Path $Root ".shots/tour-invite-$RunId.txt"
    New-Item -ItemType Directory -Path (Join-Path $Root $Folder) -Force | Out-Null
    Write-Output "RunFlow $Count player(s) in $Folder"
    $Peers = @()
    $Failures = @()
    try {
        foreach ($Seat in 1..$Count) {
            $Name = if ($Seat -eq 1) { "host" } else { "guest$Seat" }
            $Log = "$Folder/$Name.log"
            # Real time keeps the ping cooldown consistent with the network clock.
            $Arguments = @("--headless", "--max-fps", "60", "--quit-after", "8500", "--log-file", $Log,
                           "tests/RunFlow.tscn", "--", $Count, $Name, $Port, $RunId)
            $Process = Start-Process -FilePath $Engine -WorkingDirectory $Root -WindowStyle Hidden -ArgumentList $Arguments -PassThru
            $Peers += [pscustomobject]@{ Name = $Name; Process = $Process; Log = (Join-Path $Root $Log) }
        }
        foreach ($Peer in $Peers) {
            $Peer.Process.WaitForExit()
            $LogText = Get-Content -LiteralPath $Peer.Log -Encoding utf8 -Raw
            if ($Peer.Process.ExitCode -ne 0 -or $LogText -match "ERROR:" -or
                $LogText -notmatch "(?m)^PASS $Count $($Peer.Name)\s*$") {
                $Failures += $Peer.Name
                $LogText -split '\r?\n' | Select-Object -First 50
            } else {
                Write-Output $LogText
            }
        }
    } finally {
        if (Test-Path -LiteralPath $InvitePath -PathType Leaf) { Remove-Item -LiteralPath $InvitePath }
    }
    if ($Failures.Count) { throw "RunFlow failed for $($Failures -join ', ') in $Folder" }
}
