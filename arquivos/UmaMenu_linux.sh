#!/usr/bin/env bash
# Prepara o Wine/Proton para o UmaMenu, o Rampage e o Lenny's Mod Loader. Rode uma vez, com o jogo fechado.
#   Wine/Lutris/Heroic/Bottles:  WINEPREFIX="/caminho/do/prefixo" bash UmaMenu_linux.sh
#   Steam/Proton:                bash UmaMenu_linux.sh --steam [APPID]     (padrao: 1174180)
set -u
falha() { echo "ERRO: $*" >&2; exit 1; }
tem() { command -v "$1" >/dev/null 2>&1; }

cd "$(dirname "$0")" || exit 1
for f in RDR2.exe dinput8.dll ScriptHookRDR2.dll vfs.asi ModManager.Core.dll ModManager.NativeInterop.dll UmaMenu.asi UmaMenu.ini lml/mods.xml; do
    [ -e "$f" ] || falha "falta o arquivo $f nesta pasta"
done

if [ "${1:-}" = "--steam" ]; then
    app="${2:-1174180}"
    tem protontricks || falha "instale o protontricks"
    wt() { protontricks "$app" "$@"; }
    reg() { protontricks -c "wine reg add 'HKCU\\Software\\Wine\\DllOverrides' /v dinput8 /t REG_SZ /d native,builtin /f" "$app"; }
    echo "Prefixo: Steam, app $app"
else
    WINE="${WINE:-wine}"; export WINE
    tem "$WINE" || falha "wine nao encontrado (use WINE=/caminho/do/wine)"
    tem winetricks || falha "instale o winetricks"
    export WINEPREFIX="${WINEPREFIX:-$HOME/.wine}"
    [ -d "$WINEPREFIX/drive_c" ] || falha "prefixo inexistente: $WINEPREFIX (defina WINEPREFIX com o prefixo do jogo)"
    wt() { winetricks "$@"; }
    reg() { "$WINE" reg add 'HKCU\Software\Wine\DllOverrides' /v dinput8 /t REG_SZ /d native,builtin /f; }
    echo "Prefixo: $WINEPREFIX"
fi

echo "Vou configurar neste prefixo: dinput8 nativa, .NET Framework 4.8, Visual C++ 2022 e d3dcompiler_47."
echo "O .NET substitui o wine-mono e pode demorar varios minutos. Faca uma copia do prefixo se ele tiver algo importante."
read -r -p "Continuar? [s/N] " r
case "$r" in s|S|sim|Sim) ;; *) echo "Cancelado."; exit 0 ;; esac

reg || falha "nao consegui configurar a dinput8"
for v in dotnet48 vcrun2022 d3dcompiler_47; do
    echo "== $v"; wt -q "$v" || falha "a instalacao de $v falhou"
done
reg || falha "nao consegui configurar a dinput8"      # de novo, caso o winetricks tenha mexido nela
echo
echo "Pronto. Abra o jogo, carregue um save e aperte F9."
echo "Se algo falhar, veja UmaMenu.log. Se ele nem for criado, abra o jogo com:"
echo '  WINEDLLOVERRIDES="dinput8=n,b"      (na Steam: WINEDLLOVERRIDES="dinput8=n,b" %command%)'
