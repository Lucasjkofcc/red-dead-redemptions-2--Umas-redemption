# AGENTS.md

Mod de RDR2 (modo história, versão 1.0.1491.50) que troca o modelo do jogador por uma Umamusume. O repositório é o próprio pacote distribuído: binários prontos, instaladores e o código do menu.

## Mapa

| Caminho | O que é |
|---|---|
| `codigo-fonte/UmaMenu.cpp` | Todo o código do menu, em um arquivo só |
| `codigo-fonte/ScriptHookRDR2.def` | Exports usados para gerar a lib de importação |
| `codigo-fonte/corrigir_modelos.py` | Corrige malhas do avesso e o brilho dos `.ydd` |
| `arquivos/` | Espelho do que é copiado para a pasta do jogo |
| `arquivos/lml/UMA_*/` | Um mod do Lenny's Mod Loader (LML) por personagem |
| `arquivos/SHA256SUMS` | Hashes de tudo em `arquivos/`, menos dele mesmo |
| `arquivos/UmaMenu_linux.sh` | Prepara o prefixo Wine/Proton |
| `instalar.sh`, `instalar.ps1` | Instaladores; os `.bat` só chamam o `.ps1` |
| `LEIA-ME.txt` | Manual do usuário final |

São de terceiros, não edite: `dinput8.dll`, `ScriptHookRDR2.dll`, `vfs.asi`, `ModManager.*.dll`, `NLog.dll`.

## Compilar

```bash
bash codigo-fonte/build.sh        # Linux; use o zig 0.17.1 (ZIG="/caminho/do/zig")
cp codigo-fonte/UmaMenu.asi arquivos/UmaMenu.asi
```

Com o zig 0.17.1, o código da v6 gera um `UmaMenu.asi` idêntico, byte a byte, ao do pacote. Outra versão do zig também compila, mas gera um binário diferente. Use isso para conferir se o `.asi` corresponde ao código.

No Windows, `build.bat` usa o MSVC, com o caminho do Visual Studio fixo no arquivo. O build grava em `codigo-fonte/` e não atualiza `arquivos/`. Não deixe o `.asi` gerado em `codigo-fonte/`.

**Depois de mudar qualquer coisa em `arquivos/`, regenere os hashes**, senão os dois instaladores recusam o pacote:

```bash
(cd arquivos && find . -type f ! -name SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS)
```

O formato `hash  ./caminho` importa: o `instalar.ps1` lê a lista com regex e instala só o que está nela.

## Testar

Não há testes automatizados. Nunca teste o instalador na pasta real do jogo sem o usuário pedir; use uma falsa:

```bash
J="$(mktemp -d)"
python3 -c "import sys; open(sys.argv[1],'wb').write('FileVersion\0\0001.0.1491.50\0'.encode('utf-16le') + bytes(100))" "$J/RDR2.exe"
bash instalar.sh "$J"
echo s | bash instalar.sh --desinstalar "$J"
```

Ao final devem restar só o `RDR2.exe` e `UmasRedemption_backup/`. O comportamento do menu só dá para validar no jogo: peça ao usuário para testar e mandar o `UmaMenu.log`. Compilar não prova que funciona.

## Regras do UmaMenu.cpp

- **Save:** `Global_40.f_39` vai para o save e nunca pode receber o hash de uma Uma. `hold()` zera `Global_1935630.f_2` para o jogo aceitar outro modelo; `letGo()` devolve o protagonista. Todo caminho de saída (morte, missão, falha, voltar ao original) precisa terminar com os globais restaurados.
- Os índices dos globais valem só para a 1491.50. `hold()` cancela a troca se os valores forem inesperados; mantenha essa trava.
- `guard()` vigia a troca a cada quadro e desiste após 3 tentativas ou 30 s. Não crie disputa infinita com os scripts do jogo.
- Natives são chamadas por hash com `call<R>()` e `run()`. Não invente hashes: confira em uma base de natives do RDR2. Hash errado pode derrubar o jogo.
- Depois de `scriptWait()` ou de uma troca, o ped pode ter mudado: chame `playerPed()` de novo. O laço principal não pode bloquear sem `scriptWait`.
- As opções do menu são contadas a partir do fim (`n - 4` a `n - 1`, com `n = umas.size() + 4`). Para adicionar uma, ajuste `scriptMain()` e `drawMenu()` juntos.
- As funções do ScriptHook são declaradas duas vezes: `dllimport` (MSVC) e nome decorado via `__asm__` (zig). Uma nova precisa entrar nas duas e no `.def`.
- Mantenha os caminhos em Unicode (`wchar_t`) e a leitura reserva do teclado (`pollKeys`), que existe por causa do Wine/Proton.
- Ao lançar uma versão, atualize `UmaMenu v6` em `logEnv()`.

## Regras dos instaladores

- `instalar.sh` e `instalar.ps1` fazem a mesma coisa: mude os dois juntos. Diferença intencional: o `.ps1` não copia o `UmaMenu_linux.sh`.
- O `.ps1` precisa rodar no PowerShell 5.1.
- Preserve: backup só na primeira instalação, junção do `lml/mods.xml` com os mods existentes, `UmaMenu.ini` do usuário mantido e remoção só de arquivos do pacote.
- O `UmaMenu.ini` existente nunca é sobrescrito: os instaladores só acrescentam a seção `[Estamina]` e as personagens que faltam. Uma linha com `;` na frente conta como presente, então comentar esconde a personagem de vez; apagar a linha faz ela voltar na próxima instalação. Outras chaves ou seções novas precisam entrar nessa migração (bloco `UmaMenu.ini` no `.sh`, `CompletarIni` no `.ps1`), com o mesmo resultado nos dois.
- A desinstalação ignora arquivos que saíram do pacote. Se remover ou renomear algo em `arquivos/`, trate o que ficaria para trás.

## Adicionar uma personagem

1. Crie `arquivos/lml/UMA_<nome>/` copiando a estrutura de outra: `install.xml`, `<nome>.ymf`, `metapeds_<nome>.ymt`, `assets_uma_<nome>.ymt` e `uma/` (`<nome>.ymt`, `_cut`/`_em`/`_fr.ydd`, `_merge.ytd`).
2. Registre em `arquivos/lml/mods.xml`, tanto em `<Mods>` quanto em `<LoadOrder>`.
3. Adicione `Nome no menu=modelo` em `[Personagens]` no `arquivos/UmaMenu.ini`. O modelo é o `<Name>` do `metapeds_*.ymt`.
4. Regenere o `SHA256SUMS` e atualize as listas do `LEIA-ME.txt` e do `README.md`.

O `corrigir_modelos.py` precisa de numpy e de uma pasta de destino com a mesma estrutura da origem. Os modelos do pacote já têm o brilho corrigido (0.3), e o script falha de propósito neles: rode só em modelos originais (brilho perto de 2.8).

## Estilo

- Código, comentários e mensagens em português, compactos como o que já existe.
- Sem acentos em `LEIA-ME.txt`, scripts, `.ini` e textos do C++. Os `.md` podem ter.
- Finais de linha: CRLF em `INSTALAR.bat`, `DESINSTALAR.bat`, `instalar.ps1`, `LEIA-ME.txt`, `UmaMenu.cpp`, `lml.ini` e `mods.xml`. LF nos `.sh` (CRLF os quebra) e no restante do código.
- Não publique o pacote sem o usuário pedir: ele contém binários e modelos de terceiros.
