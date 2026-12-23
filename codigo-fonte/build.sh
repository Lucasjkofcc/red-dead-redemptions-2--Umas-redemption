#!/usr/bin/env bash
# Compila no Linux. Precisa do zig:  ZIG="/caminho/do/zig" bash build.sh
set -e
cd "$(dirname "$0")"; ZIG="${ZIG:-zig}"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
$ZIG dlltool -m i386:x86-64 -d ScriptHookRDR2.def -l "$T/libshook.a"
$ZIG c++ -target x86_64-windows-gnu -std=c++17 -O2 -s -fno-sanitize=undefined -shared UmaMenu.cpp "$T/libshook.a" -luser32 -o "$T/UmaMenu.dll"
cp "$T/UmaMenu.dll" UmaMenu.asi
