#!/usr/bin/env bash
# Instala (ou remove) o mod Umas Redemption no Red Dead Redemption 2.
#   bash instalar.sh                      procura o jogo e instala
#   bash instalar.sh "/pasta/do/jogo"     instala nessa pasta
#   bash instalar.sh --desinstalar ["/pasta/do/jogo"]
set -euo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ORIGEM="$AQUI/arquivos"
falha() { echo "ERRO: $*" >&2; exit 1; }
sim() { local r=""; read -r -p "$1 [s/N] " r || true; [[ "$r" =~ ^[sS] ]]; }

REMOVER=0; JOGO=""
for a in "$@"; do case "$a" in
    --desinstalar) REMOVER=1 ;;
    -h|--help|--ajuda) sed -n '2,5s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*) falha "opcao desconhecida: $a" ;;
    *) JOGO="$a" ;;
esac; done
command -v python3 >/dev/null || falha "instale o python3"
[ -f "$ORIGEM/UmaMenu.asi" ] && [ -f "$ORIGEM/SHA256SUMS" ] || falha "a pasta 'arquivos' esta incompleta (extraia o pacote inteiro)"

if [ -z "$JOGO" ]; then
    echo "Procurando o jogo (pode levar alguns segundos)..."
    EU="$(id -un)"; LUGARES=()
    for p in "$HOME" "/run/media/$EU" "/media/$EU" /mnt; do [ -d "$p" ] && LUGARES+=("$p"); done
    mapfile -d '' -t ACHADOS < <(timeout 40 find "${LUGARES[@]}" -maxdepth 9 \( -name .cache -o -name dosdevices -o -name node_modules \) -prune -o -type f -name RDR2.exe -print0 2>/dev/null || true)
    if [ "${#ACHADOS[@]}" -eq 1 ]; then
        JOGO="$(dirname "${ACHADOS[0]}")"
    elif [ "${#ACHADOS[@]}" -gt 1 ]; then
        for i in "${!ACHADOS[@]}"; do echo "  $((i+1))) $(dirname "${ACHADOS[$i]}")"; done
        read -r -p "Qual deles? " n || true
        [[ "${n:-}" =~ ^[0-9]{1,3}$ ]] && [ "$n" -ge 1 ] && [ "$n" -le "${#ACHADOS[@]}" ] || falha "escolha invalida"
        JOGO="$(dirname "${ACHADOS[$((n-1))]}")"
    else
        read -r -p "Nao achei. Digite a pasta do jogo (onde fica o RDR2.exe): " JOGO || true
    fi
fi
[ -n "$JOGO" ] && [ -f "$JOGO/RDR2.exe" ] || falha "nao ha RDR2.exe em: $JOGO"
JOGO="$(cd "$JOGO" && pwd)"; [ -w "$JOGO" ] || falha "sem permissao para gravar em: $JOGO"
echo "Jogo: $JOGO"
if pgrep -x 'RDR2.exe' >/dev/null; then falha "feche o jogo primeiro"; fi
DADOS="$JOGO/UmasRedemption_backup"; LISTA="$DADOS/instalados.txt"

if [ "$REMOVER" = 1 ]; then
    [ -f "$LISTA" ] || falha "este instalador nao foi usado nesta pasta"
    sim "Remover o mod e restaurar os arquivos anteriores?" || { echo "Cancelado."; exit 0; }
    while IFS= read -r f; do
        # so mexe em arquivos que fazem parte deste pacote
        case "$f" in ''|/*|*..*) continue ;; esac
        [ -f "$ORIGEM/$f" ] || continue
        if [ -f "$DADOS/originais/$f" ]; then cp -p "$DADOS/originais/$f" "$JOGO/$f"
        else rm -f -- "${JOGO:?}/${f:?}"; fi
    done < "$LISTA"
    for d in "$ORIGEM"/lml/*/; do                      # rmdir so apaga pastas vazias
        d="lml/$(basename "$d")"; rmdir "$JOGO/$d/uma" 2>/dev/null || true; rmdir "$JOGO/$d" 2>/dev/null || true
    done
    rmdir "$JOGO/lml" 2>/dev/null || true
    mv "$LISTA" "$LISTA.removido"
    echo "Mod removido. As copias dos arquivos anteriores continuam em: $DADOS"
    exit 0
fi

echo "Conferindo o pacote..."
(cd "$ORIGEM" && sha256sum --quiet -c SHA256SUMS) || falha "ha arquivos corrompidos no pacote"
VERSAO="$(python3 -I - "$JOGO/RDR2.exe" <<'P'
import mmap, sys
with open(sys.argv[1], 'rb') as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as m:
    k = 'FileVersion'.encode('utf-16le'); i = m.find(k)
    print(m[i + len(k):i + len(k) + 60].decode('utf-16le', 'ignore').strip('\0 ').split('\0')[0].strip() if i >= 0 else '?')
P
)" || VERSAO="?"
echo "Versao do jogo: $VERSAO"
case "$VERSAO" in
    1.0.1491.50*) ;;
    *) echo "AVISO: o mod foi feito para a 1.0.1491.50. Em outra versao a troca de personagem pode nao funcionar."
       sim "Continuar mesmo assim?" || { echo "Cancelado."; exit 0; } ;;
esac

if [ -f "$JOGO/lml/mods.xml" ]; then                   # confere antes de copiar qualquer coisa
    python3 -I -c 'import sys, xml.etree.ElementTree as E; E.parse(sys.argv[1])' "$JOGO/lml/mods.xml" 2>/dev/null \
        || falha "o lml/mods.xml atual esta com erro; corrija ou renomeie esse arquivo e rode de novo"
fi
mkdir -p "$DADOS/originais"; touch "$LISTA"
N=0
while IFS= read -r -d '' f; do
    f="${f#./}"; [ "$f" = SHA256SUMS ] && continue
    alvo="$JOGO/$f"
    if ! grep -Fxq -- "$f" "$LISTA"; then              # primeira vez: guarda o que existia antes
        if [ -f "$alvo" ]; then mkdir -p "$(dirname "$DADOS/originais/$f")"; cp -p "$alvo" "$DADOS/originais/$f"; fi
        printf '%s\n' "$f" >> "$LISTA"
    fi
    mkdir -p "$(dirname "$alvo")"
    case "$f" in
        lml/mods.xml)                                   # junta com os outros mods do LML em vez de substituir
            python3 -I - "$ORIGEM/$f" "$alvo" <<'P'
import os, sys, xml.etree.ElementTree as E
novo, alvo = sys.argv[1:]
a = E.parse(novo).getroot()
if os.path.exists(alvo):
    b = E.parse(alvo).getroot()
    for sec in ('Mods', 'LoadOrder'):
        if b.find(sec) is None: E.SubElement(b, sec)
    tem = {m.get('folder', '').lower(): m for m in b.find('Mods')}
    for m in a.find('Mods'):
        v = tem.get(m.get('folder').lower())
        if v is None: b.find('Mods').append(m)
        elif v.find('Enabled') is not None: v.find('Enabled').text = 'true'
    ordem = {(m.text or '').lower() for m in b.find('LoadOrder')}
    for m in a.find('LoadOrder'):
        if m.text.lower() not in ordem: b.find('LoadOrder').append(m)
    a = b
if hasattr(E, 'indent'): E.indent(a)
E.ElementTree(a).write(alvo + '.novo', encoding='utf-8', xml_declaration=True); os.replace(alvo + '.novo', alvo)
P
            ;;
        UmaMenu.ini)                                    # mantem as suas configuracoes
            if [ ! -f "$alvo" ]; then cp "$ORIGEM/$f" "$alvo"
            else python3 -I - "$ORIGEM/$f" "$alvo" <<'P'
# so acrescenta o que falta: [Estamina] e personagens novas (linha com ; na frente conta como presente)
import os, sys
novo, alvo = (open(a, 'rb').read().decode('latin-1') for a in sys.argv[1:])
if alvo[:2] in ('\xff\xfe', '\xfe\xff'):
    print('AVISO: UmaMenu.ini esta em UTF-16; nao acrescentei as personagens novas.'); sys.exit()
def secao(ls, nome):                                    # (primeira linha, fim) da secao, ou None
    i = next((i for i, l in enumerate(ls) if l.strip().lower() == '[' + nome + ']'), None)
    if i is None: return None
    return i + 1, next((j for j in range(i + 1, len(ls)) if ls[j].lstrip().startswith('[')), len(ls))
def pares(ls): return [[x.strip() for x in l.strip().lstrip('; ').split('=', 1)] for l in ls if '=' in l]
fim = '\r\n' if '\r\n' in alvo or '\n' not in alvo else '\n'
a, b = novo.replace('\r\n', '\n').split('\n'), alvo.replace('\r\n', '\n').rstrip('\n').split('\n'); antes = list(b)
if not secao(b, 'estamina'): b += ['', '[Estamina]', 'Infinita=0']
if not secao(b, 'personagens'): b += ['', '[Personagens]']
i, j = secao(b, 'personagens'); tem = pares(b[i:j])
nomes, modelos = {p[0].lower() for p in tem}, {p[1].lower() for p in tem}
x, y = secao(a, 'personagens')
falta = [n + '=' + m for n, m in pares([l for l in a[x:y] if not l.startswith(';')]) if n.lower() not in nomes and m.lower() not in modelos]
while j > i and not b[j - 1].strip(): j -= 1
b[j:j] = falta
if b != antes:
    with open(sys.argv[2] + '.novo', 'wb') as s: s.write((fim.join(b) + fim).encode('latin-1'))
    os.replace(sys.argv[2] + '.novo', sys.argv[2])
if falta: print('Personagens novas no UmaMenu.ini: ' + ', '.join(l.split('=')[0] for l in falta))
P
            fi ;;
        *) cp "$ORIGEM/$f" "$alvo.novo"; mv -f "$alvo.novo" "$alvo" ;;
    esac
    N=$((N+1))
done < <(cd "$ORIGEM" && find . -type f -print0)
echo "$N arquivos instalados. Copia dos anteriores: $DADOS/originais"

H="$JOGO/RampageFiles/Hotkeys.json"
if [ -f "$H" ] && grep -q '"Teleport Key": 120' "$H" && grep -q '"Teleport Key Toggle": true' "$H"; then
    echo "AVISO: o Rampage tambem usa F9 (teleporte). Mude a tecla no Rampage ou em UmaMenu.ini."
fi
echo
echo "O Wine/Proton precisa de .NET 4.8, Visual C++ 2022 e dinput8 configurada (so na primeira vez)."
echo "Se o mod ja funciona nesse prefixo, NAO precisa. Se nao, rode, com o jogo fechado:"
echo "  WINEPREFIX=\"/caminho/do/prefixo\" bash \"$JOGO/UmaMenu_linux.sh\"   (Wine, Lutris, Heroic, Bottles)"
echo "  bash \"$JOGO/UmaMenu_linux.sh\" --steam   (Steam)"
echo
echo "Pronto! Abra o jogo, carregue o save e aperte F9."
