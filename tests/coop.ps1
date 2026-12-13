param(
    [string]$Godot = "Godot_v4.7.2-stable_win64_console.exe",
    [ValidateSet(1, 2, 3)][int[]]$Players = @(1, 2, 3),
    [int]$Port = 17833
)

$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Engine = (Get-Command $Godot).Source
$Logs = Join-Path $Root ".shots"
New-Item -Path $Logs -ItemType Directory -Force | Out-Null

foreach ($Count in $Players) {
    $Processes = @()
    $ActivePort = $Port + $Count
    # Share the invite only with this run's local peers. No join code in logs.
    $RunId = [guid]::NewGuid().ToString("N")
    $InvitePath = Join-Path $Logs "tour-invite-$RunId.txt"
    foreach ($Seat in 1..$Count) {
        $Name = if ($Seat -eq 1) { "host" } else { "guest$Seat" }
        $Log = ".shots/tour-$Count-$Name.log"
        # Run the solo walks at a deterministic physics tick. ENet uses real time.
        $Clock = if ($Count -eq 1) { "--fixed-fps" } else { "--max-fps" }
        $Arguments = @("--headless", $Clock, "60", "--quit-after", "8500", "--log-file", $Log,
                       "tests/CoopFlow.tscn", "--", $Count, $Name, $ActivePort, $RunId)
        $Process = Start-Process -FilePath $Engine -WorkingDirectory $Root -WindowStyle Hidden -ArgumentList $Arguments -PassThru
        $Processes += [pscustomobject]@{ Process = $Process; Log = (Join-Path $Root $Log) }
    }
    $Failed = @()
    foreach ($Entry in $Processes) {
        $Entry.Process.WaitForExit()
        $Contents = Get-Content -Encoding utf8 -LiteralPath $Entry.Log -Raw
        if ($Entry.Process.ExitCode -ne 0 -or $Contents -notmatch '(?m)^PASS ' -or $Contents -match 'ERROR:') {
            $Failed += $Entry.Log
            $Contents -split '\r?\n' | Select-Object -First 30
        } else {
            Write-Output $Contents
        }
    }
    if (Test-Path -LiteralPath $InvitePath -PathType Leaf) {
        Remove-Item -LiteralPath $InvitePath
    }
    if ($Failed.Count) { throw "Game flow failed. See $($Failed -join ', ')" }
}
