# Build from a clean staged copy. Requires the official Godot 4.7.2 Windows editor
# and its matching export templates (or -Template <windows_release_x86_64.exe>).
param(
    [string] $Godot = "Godot_v4.7.2-stable_win64_console.exe",
    [string] $Template
)

$ErrorActionPreference = "Stop"
$global:ProgressPreference = "SilentlyContinue"
$root = Split-Path -Parent $PSScriptRoot
$console = (Get-Command $Godot -CommandType Application).Source
$editor = $console -replace '_console\.exe$', '.exe'
if ((Get-Item -LiteralPath $editor).VersionInfo.FileVersion -ne "4.7.2") {
    throw "Expected the Godot 4.7.2 editor."
}
if (!$Template) {
    $Template = Join-Path $env:APPDATA "Godot/export_templates/4.7.2.stable/windows_release_x86_64.exe"
    if (!(Test-Path -LiteralPath $Template)) {
        $Template = Join-Path $root ".build/windows_release_x86_64.exe"
    }
}
if (!(Test-Path -LiteralPath $Template) -or (Get-Item -LiteralPath $Template).VersionInfo.FileVersion -ne "4.7.2") {
    throw "Install Godot 4.7.2 export templates or pass -Template with the matching Windows x64 release executable."
}
$Template = (Resolve-Path -LiteralPath $Template).Path.Replace('\', '/')
$cache = (New-Item -ItemType Directory -Path "$root/.build" -Force).FullName
$builds = (New-Item -ItemType Directory -Path "$root/builds" -Force).FullName
if (!(Test-Path -LiteralPath "$builds/.gdignore")) {
    New-Item -ItemType File -Path "$builds/.gdignore" | Out-Null
}
$work = (New-Item -ItemType Directory -Path "$cache/export-$([guid]::NewGuid())").FullName

function Invoke-TrenchcoopBuildStep([string]$Name, [string]$Directory, [string]$Exe, [string]$Options) {
    $log = "$cache/$Name.log"
    Write-Host "Running $Name..."
    $arguments = "--headless --log-file `"$log`" $Options"
    $process = Start-Process -FilePath $Exe -ArgumentList $arguments -WorkingDirectory $Directory -WindowStyle Hidden -Wait -PassThru
    $errors = Select-String -LiteralPath $log -Pattern '(^|\s)ERROR:|Parse Error:'
    if ($process.ExitCode -ne 0 -or $errors) {
        Get-Content -LiteralPath $log | Select-Object -Last 40
        throw "$Name failed. See $log"
    }
}

try {
    # Self-contained editor avoids changing the developer's profile during imports.
    $engine = (New-Item -ItemType Directory -Path "$work/engine").FullName
    Copy-Item -LiteralPath $editor -Destination $engine
    New-Item -ItemType File -Path "$engine/_sc_" | Out-Null
    $exe = Join-Path $engine (Split-Path -Leaf $editor)
    $stage = (New-Item -ItemType Directory -Path "$work/project").FullName
    $release = (New-Item -ItemType Directory -Path "$work/Trenchcoop").FullName
    foreach ($item in "assets", "scripts", "shaders", "scenes", "project.godot", "icon.svg") {
        Copy-Item -Path "$root/$item" -Destination $stage -Recurse -Exclude "*.import"
    }
    # Raw bytes are required for GLTFDocument, SVG scaling and MP3 buffer playback.
    # Godot otherwise replaces these files with editor-specific import artifacts.
    Get-ChildItem "$stage/assets" -Recurse -File -Include *.png,*.svg,*.mp3,*.wav,*.glb | ForEach-Object {
        [IO.File]::WriteAllText($_.FullName + ".import", "[remap]`nimporter=`"keep`"`n")
    }
    $preset = [IO.File]::ReadAllText("$root/export_presets.cfg")
    $preset = $preset.Replace('custom_template/release=""', "custom_template/release=`"$Template`"")
    [IO.File]::WriteAllText("$stage/export_presets.cfg", $preset)
    Invoke-TrenchcoopBuildStep "import" $stage $exe "--import"
    Invoke-TrenchcoopBuildStep "export" $stage $exe "--export-release `"Windows Desktop`" `"$release/Trenchcoop.exe`""

    $check = (New-Item -ItemType Directory -Path "$work/check").FullName
    [IO.File]::WriteAllText("$check/project.godot", "config_version=5")
    Invoke-TrenchcoopBuildStep "verify" $check $exe "--script `"$root/tools/verify_pack.gd`" -- `"$stage`" `"$release`""
    Write-Host (Select-String -LiteralPath "$cache/verify.log" -Pattern "Verified").Line
    # Exercise the actual packed menu from outside the source tree before zipping.
    Invoke-TrenchcoopBuildStep "fps" $check $exe "--main-pack `"$release/Trenchcoop.pck`" --script `"$root/tools/verify_fps.gd`" --quit-after 120 -- `"$check`""
    if (!(Select-String -LiteralPath "$cache/fps.log" -Quiet -SimpleMatch "Verified 60 and 120 FPS")) {
        throw "Release frame limit check did not finish. See $cache/fps.log"
    }
    Invoke-TrenchcoopBuildStep "boot" $release "$release/Trenchcoop.exe" "--quit-after 10"
    Copy-Item -LiteralPath "$stage/assets/fonts/OFL.txt" -Destination "$release/Jua-OFL.txt"
    Copy-Item -LiteralPath "$root/PLAY_KO.txt" -Destination "$release/PLAY_KO.txt"
    Copy-Item -LiteralPath "$root/PLAY_EN.txt" -Destination "$release/PLAY_EN.txt"
    $zip = "$builds/Trenchcoop-Windows-x64.zip"
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $arc = [IO.Compression.ZipFile]::Open($zip, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($f in Get-ChildItem -LiteralPath $release -File) {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($arc, $f.FullName, "Trenchcoop/$($f.Name)", [IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    } finally { $arc.Dispose() }
    Copy-Item -LiteralPath $release -Destination $builds -Recurse -Force
    Write-Host "Ready: $zip"
}
finally {
    # Only remove the unique scratch directory created above.
    $resolved = (Resolve-Path -LiteralPath $work).Path
    if ((Split-Path -Parent $resolved) -eq $cache -and (Split-Path -Leaf $resolved) -match '^export-[0-9a-f-]{36}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
