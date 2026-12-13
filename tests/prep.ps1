param(
    [string]$Godot = "Godot_v4.7.2-stable_win64_console.exe",
    [ValidateRange(1024,65534)][int]$Port = (Get-Random -Minimum 22000 -Maximum 39000),
    [switch]$Headless
)

# Default is a rendered run. -Headless runs only input, state and networking.
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Engine = (Get-Command $Godot).Source
$Run = [guid]::NewGuid().ToString("N")
$Folder = ".shots/prep/$Run"
$Output = Join-Path $Root $Folder
New-Item -ItemType Directory -Path $Output -Force | Out-Null
Write-Output "PrepFlow UDP $Port in $Output"
$Sizes = [ordered]@{host="1366x768"; guest2="960x540"; guest3="1024x768"}
$Peers = @()
$Failures = @()
try {
    foreach ($Seat in $Sizes.Keys) {
        $Log = "$Folder/$Seat.log"
        $Arguments = @("--windowed","--resolution",$Sizes[$Seat],"--audio-driver","Dummy",
                       "--max-fps","24","--quit-after","4200","--log-file",$Log)
        if ($Headless) { $Arguments += "--headless" }
        $Arguments += @("tests/PrepFlow.tscn","--",$Seat,$Port,$Run,"--profile-test")
        $Process = Start-Process -FilePath $Engine -WorkingDirectory $Root -WindowStyle Hidden -ArgumentList $Arguments -PassThru
        $Peers += [pscustomobject]@{Seat=$Seat; Process=$Process; Log=(Join-Path $Root $Log)}
    }
    $Deadline = [DateTime]::UtcNow.AddSeconds(180)
    foreach ($Peer in $Peers) {
        $Remaining = [Math]::Max(1, [int]($Deadline - [DateTime]::UtcNow).TotalMilliseconds)
        if (-not $Peer.Process.WaitForExit($Remaining)) { throw "PrepFlow timeout in $Output" }
        $Text = Get-Content -LiteralPath $Peer.Log -Raw -Encoding utf8
        Write-Output $Text
        $Shots = @(Get-ChildItem -LiteralPath $Output -Filter "$($Peer.Seat)-*.png")
        if ($Peer.Process.ExitCode -ne 0 -or $Text -match "ERROR:" -or
            $Text -notmatch "(?m)^PASS prep $($Peer.Seat)\s*$" -or
            (-not $Headless -and $Shots.Count -ne 22)) {
            $Failures += $Peer.Seat
        }
    }
} finally {
    foreach ($Peer in $Peers) {
        if (-not $Peer.Process.HasExited) { Stop-Process -InputObject $Peer.Process }
    }
}
if ($Failures.Count) { throw "PrepFlow failed for $($Failures -join ', ') in $Output" }
