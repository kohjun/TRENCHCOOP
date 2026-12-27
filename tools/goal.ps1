# Run from the project root with pwsh -File tools/goal.ps1 <check> -Phase N.
param(
    [Parameter(Mandatory,Position=0)][string]$Check,
    [ValidateRange(0,4)][int]$Phase=4,
    [string]$Size="1366x768",
    [string]$Godot="Godot_v4.7.2-stable_win64_console.exe"
)
$ErrorActionPreference="Stop"
[Console]::OutputEncoding=[Text.Encoding]::UTF8
foreach($cmd in "Out-File","Set-Content","Add-Content","Get-Content","Select-String"){
    $PSDefaultParameterValues["${cmd}:Encoding"]="utf8"
}
Set-Location (Split-Path -Parent $PSScriptRoot)
Get-Content GOAL_TRACKER.md -Encoding utf8 | Select-Object -First 7
$headless=@{typecheck="TypeCheck";profile="ProfileFlow";walk="FieldWalk";edge="FieldEdge";
    score="ScoreCheck";foley="FoleyCheck";orders="MartOrders";feet="FootworkFlow";collision="CollisionCheck";curve="CurveFlow";patrol="PatrolFlow";
    glove="GloveFlow";parcel_feel="ParcelFeel";parcel_audio="ParcelAudio";mishap="MishapFlow";deflection="DeflectionFlow";
    cover="CoverActFlow";boots="BootPressureFlow";laundry="EncoreFlow";invites="OnlineInvites";review="ReviewBeat";
    interp="NetInterpFlow";rehearsal="RehearsalFlow";slapstick="SlapstickVoiceFlow";bots="BotFlow";bot_field="BotFieldFlow"}
$graphical=@{visuals="VisualAudit";effects="ImpactCheck";audio="AudioMatrix";stress="StressFlow";
    smoke="UIFlow";restart="UIFlow";practice="PracticeFlow";options="PcFlow";mishap_shots="MishapShots"}
$multiplayer=@("run","coop","rooms","voice","prep","mishaps","encore")
$checks=@("audit","lint","build")+$multiplayer+@($headless.Keys)+@($graphical.Keys)
if($Check -notin $checks){throw "Unknown test $Check"}
$dir=(New-Item -ItemType Directory -Force -Path .tmp).FullName
foreach ($folder in ".shots",".tmp/screenshots"){
    New-Item -ItemType Directory -Path $folder -Force |Out-Null
}
if(!(Test-Path -LiteralPath ".tmp/.gdignore")){New-Item -ItemType File -Path ".tmp/.gdignore"|Out-Null}
$stem="$dir/p$Phase-$Check"
$log="$stem.log"
"cmd=pwsh -File tools/goal.ps1 $Check -Phase $Phase -Size $Size" | Set-Content -LiteralPath $log
"revision=$(git rev-parse HEAD)  Godot=$Godot" | Add-Content -LiteralPath $log
$expected="PASS"
$global:LASTEXITCODE=0
try{
    if($Check -eq "build"){
        & ./tools/build_windows.ps1 *>> $log
        $rc=$LASTEXITCODE
        foreach($step in "import","export","verify","fps","boot"){
            Copy-Item -LiteralPath ".build/$step.log" -Destination "$stem-$step.log"
            Get-Content -LiteralPath "$stem-$step.log" | Add-Content -LiteralPath $log
        }
        # Verify the shipped ZIP, including the executable and PCK from the boot check.
        $zip = (Resolve-Path -LiteralPath builds/Trenchcoop-Windows-x64.zip).Path
        $package = [IO.Compression.ZipFile]::OpenRead($zip)
        try {
            $files = @("Trenchcoop.exe","Trenchcoop.pck","PLAY_EN.txt","PLAY_KO.txt","Godot-LICENSES.txt","Jua-OFL.txt")
            foreach ($file in $files) {
                $entry = $package.GetEntry("Trenchcoop/$file")
                if (!$entry -or !$entry.Length) {throw "Missing release file $file"}
                $inputStream = $entry.Open()
                try { $digest = (Get-FileHash -InputStream $inputStream -Algorithm SHA256).Hash }
                finally { $inputStream.Dispose() }
                $original = if ($file -like "PLAY_*") { $file } else { "builds/Trenchcoop/$file" }
                if ($digest -ne (Get-FileHash -LiteralPath $original).Hash) {throw "ZIP mismatch for $file"}
                "ZIP $file bytes=$($entry.Length) sha256=$digest" | Add-Content -LiteralPath $log
            }
        } finally { $package.Dispose() }
        "ZIP sha256=$((Get-FileHash -LiteralPath $zip).Hash)" | Add-Content -LiteralPath $log
        $expected="Verified [0-9]+ assets and shaders"
    }elseif($Check -in @("audit","lint")){
        $file=if($Check -eq "audit"){"inventory"}else{"lint"}
        & python -X utf8 "tools/goal_$file.py" *>> $log
        $rc=$LASTEXITCODE
        $expected=if($Check -eq "lint"){'^gdtoolkit .+ errors=0$'}else{'^PASS inventory '}
    }elseif($Check -in $multiplayer){
        $params=if($Check -eq "prep"){@{Headless=$true}}else{@{}}
        $script=if($Check -eq "encore"){"Encore"}else{$Check}
        & "./tests/$script.ps1" @params *>> $log
        $rc=$LASTEXITCODE
    }else{
        $engine=(Get-Command $Godot -CommandType Application).Source
        # Audio capture measures wall time. A blank viewport can consume the frame
        # limit before the realtime mixer has completed its final cue.
        $frameLimit = if ($Check -eq "audio") { "120000" } elseif ($Check -in @("bots","bot_field")) { "30000" } else { "18000" }
        $opt=@("--path",".","--log-file","$stem-engine.log","--quit-after",$frameLimit)
        $flags=@()
        if($headless.ContainsKey($Check)){
            $scene=$headless[$Check]
            $opt+="--headless"
            if($Check -notin @("score","foley","typecheck","parcel_audio")){$opt+=@("--fixed-fps","60")}
            if($Check -in @("bots","bot_field")){$flags+="--profile-test"}
        }else{
            $scene=$graphical[$Check]
            $opt+=@("--resolution",$Size)
            if($Check -eq "stress"){$opt+="--disable-vsync"}
            elseif($Check -in @("smoke","restart","audio","effects","options")){$opt+=@("--max-fps","60")}
            else{$opt+=@("--fixed-fps","30")}
            $flags+=@("--profile-test","--english")
            if($Check -eq "smoke"){$flags=@("--profile-test","--verdict")}
            if($Check -eq "restart"){$flags=@("--profile-test","--reopen")}
            if($Check -eq "audio"){$opt+=@("--disable-vsync","--audio-driver","Dummy")}
        }
        # Keep QA profiles and any self-generated logs away from player saves.
        $env:APPDATA=(New-Item -ItemType Directory -Path "$dir/qa-user" -Force).FullName
        $env:LOCALAPPDATA=$env:APPDATA
        $opt+="tests/$scene.tscn"
        if($flags){$opt+="--";$opt+=$flags}
        "$engine $($opt -join ' ')"|Add-Content -LiteralPath $log
        & $engine @opt *>> $log
        $rc=$LASTEXITCODE
    }
}catch{
    $_ | Out-String | Add-Content -LiteralPath $log
    $rc=1
}
$issues=@(Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|\bERROR:|Parse Error:|SHADER ERROR|Failed to load|Failed loading|Could not load|Invalid score part|^FAIL\b|Missing (font|asset|texture|shader|model)')
$passed=Select-String -LiteralPath $log -Pattern $expected -Quiet
"exit=$rc errors=$($issues.Count) marker=$passed" |Add-Content -LiteralPath $log
Get-Content $log -Tail 7
if($rc -ne 0 -or $issues.Count -or !$passed){
    $issues |Select-Object -First 4
    throw "Check failed. Inspect $log"
}
