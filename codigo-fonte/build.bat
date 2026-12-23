@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
cd /d "%~dp0"
lib /nologo /def:ScriptHookRDR2.def /machine:x64 /out:ScriptHookRDR2.lib
cl /nologo /std:c++17 /O2 /EHsc /MT /W3 /LD UmaMenu.cpp /Fe:UmaMenu.asi ScriptHookRDR2.lib user32.lib
