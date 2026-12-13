#!/usr/bin/env bash
# Dev helper: tools/shots.sh <out-name> [only=a,b,c]  -> renders screenshots into .shots/<out-name>
G="/c/Users/kohju/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
cd /c/Trenchcoop
ARGS="--shots=C:/Trenchcoop/.shots/$1"
[ -n "$2" ] && ARGS="$ARGS --only=$2"
[ -n "$4" ] && ARGS="$ARGS --exec=$4"
"$G" --path . -- $ARGS 2>&1 | grep -v '^\[shot\]\|^$\|^Godot Engine\|^Vulkan' | head -${3:-40}
