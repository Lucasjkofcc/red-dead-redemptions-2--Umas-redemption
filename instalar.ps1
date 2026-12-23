# Instala (ou remove) o mod Umas Redemption no Red Dead Redemption 2 (Windows 10/11, PowerShell 5.1 ou mais novo).
# Use pelos arquivos INSTALAR.bat e DESINSTALAR.bat.
param([string]$Jogo = '', [switch]$Desinstalar)
$ErrorActionPreference = 'Stop'
$Origem = Join-Path $PSScriptRoot 'arquivos'
$NoWindows = ($env:OS -eq 'Windows_NT')
$Utf8 = New-Object System.Text.UTF8Encoding($false)
function Falha($m) { Write-Host "ERRO: $m" -ForegroundColor Red; exit 1 }
function Sim($p) { return ((Read-Host "$p [s/N]") -match '^\s*[sS]') }
function Existe($p) { return (Test-Path -LiteralPath $p -PathType Leaf) }
function CriarPasta($p) { [void][IO.Directory]::CreateDirectory($p) }

function AcharSecao($ls, $nome) {                       # indices (primeira linha, fim) da secao, ou nada
    for ($i = 0; $i -lt $ls.Count; $i++) {
        if ($ls[$i].Trim() -ne "[$nome]") { continue }
        for ($j = $i + 1; $j -lt $ls.Count -and -not $ls[$j].TrimStart().StartsWith('['); $j++) { }
        return ($i + 1), $j
    }
}
function CompletarIni($origem, $alvo) {
    # so acrescenta o que falta: [Estamina] e personagens novas (linha com ; na frente conta como presente)
    $l1 = [Text.Encoding]::GetEncoding(28591)           # Latin-1: devolve os mesmos bytes, seja qual for a codificacao
    $t = $l1.GetString([IO.File]::ReadAllBytes($alvo)); $novo = $l1.GetString([IO.File]::ReadAllBytes($origem))
    if ($t.Length -ge 2 -and (([int]$t[0] -eq 255 -and [int]$t[1] -eq 254) -or ([int]$t[0] -eq 254 -and [int]$t[1] -eq 255))) {
        Write-Host 'AVISO: UmaMenu.ini esta em UTF-16; nao acrescentei as personagens novas.' -ForegroundColor Yellow; return
    }
    $fim = "`n"; if ($t.Contains("`r`n") -or -not $t.Contains("`n")) { $fim = "`r`n" }
    $a = $novo.Replace("`r`n", "`n").Split("`n")
    $b = New-Object System.Collections.Generic.List[string]
    foreach ($l in $t.Replace("`r`n", "`n").TrimEnd("`n").Split("`n")) { $b.Add($l) }
    $antes = $b.Count
    if (-not (AcharSecao $b 'Estamina')) { $b.Add(''); $b.Add('[Estamina]'); $b.Add('Infinita=0') }
    if (-not (AcharSecao $b 'Personagens')) { $b.Add(''); $b.Add('[Personagens]') }
    $i, $j = AcharSecao $b 'Personagens'; $tem = @{}
    for ($k = $i; $k -lt $j; $k++) {
        $n, $m = $b[$k].Trim().TrimStart(';', ' ') -split '=', 2
        if ($null -ne $m) { $tem["n:$($n.Trim().ToLower())"] = 1; $tem["m:$($m.Trim().ToLower())"] = 1 }
    }
    while ($j -gt $i -and -not $b[$j - 1].Trim()) { $j-- }
    $x, $y = AcharSecao $a 'Personagens'; $nomes = @()
    for ($k = $x; $k -lt $y; $k++) {
        if ($a[$k].StartsWith(';')) { continue }
        $n, $m = $a[$k] -split '=', 2
        if ($null -eq $m) { continue }
        $n = $n.Trim(); $m = $m.Trim()
        if ($tem.ContainsKey("n:$($n.ToLower())") -or $tem.ContainsKey("m:$($m.ToLower())")) { continue }
        $b.Insert($j, "$n=$m"); $j++; $nomes += $n
    }
    if ($b.Count -ne $antes) { [IO.File]::WriteAllBytes($alvo, $l1.GetBytes(($b -join $fim) + $fim)) }
    if ($nomes.Count) { Write-Host "Personagens novas no UmaMenu.ini: $($nomes -join ', ')" }
}

function ProcurarJogo {
    $c = New-Object System.Collections.Generic.List[string]
    foreach ($k in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
        $r = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
        if (-not $r) { continue }
        foreach ($s in $r.SteamPath, $r.InstallPath) {
            if (-not $s) { continue }
            $c.Add("$s/steamapps/common/Red Dead Redemption 2")
            $v = "$s/steamapps/libraryfolders.vdf"
            if (Existe $v) {
                foreach ($m in [regex]::Matches([IO.File]::ReadAllText($v), '"path"\s+"([^"]+)"')) {
                    $c.Add($m.Groups[1].Value.Replace('\\', '\') + '/steamapps/common/Red Dead Redemption 2')
                }
            }
        }
    }
    foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Rockstar Games\Red Dead Redemption 2', 'HKLM:\SOFTWARE\Rockstar Games\Red Dead Redemption 2') {
        $r = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
        if ($r -and $r.InstallFolder) { $c.Add($r.InstallFolder) }
    }
    if ($env:ProgramData) {
        Get-ChildItem -Path "$env:ProgramData/Epic/EpicGamesLauncher/Data/Manifests/*.item" -ErrorAction SilentlyContinue | ForEach-Object {
            try { $c.Add((ConvertFrom-Json ([IO.File]::ReadAllText($_.FullName))).InstallLocation) } catch { }
        }
    }
    foreach ($d in [IO.DriveInfo]::GetDrives()) {
        if (-not $NoWindows -or $d.DriveType -ne 'Fixed' -or -not $d.IsReady) { continue }
        foreach ($p in '', 'Games/', 'Jogos/', 'Instalados/', 'SteamLibrary/steamapps/common/', 'Epic Games/', 'Program Files/', 'Program Files/Epic Games/', 'Program Files/Rockstar Games/', 'Program Files (x86)/') {
            $c.Add($d.RootDirectory.FullName + $p + 'Red Dead Redemption 2')
        }
    }
    $vistos = @{}
    foreach ($p in $c) {
        if (-not $p) { continue }
        try { $p = [IO.Path]::GetFullPath($p).TrimEnd('\', '/') } catch { continue }
        if ((Existe "$p/RDR2.exe") -and -not $vistos.ContainsKey($p.ToLower())) { $vistos[$p.ToLower()] = 1; $p }
    }
}

try {
    if (-not (Existe "$Origem/UmaMenu.asi") -or -not (Existe "$Origem/SHA256SUMS")) {
        Falha "a pasta 'arquivos' esta incompleta. Extraia o ZIP inteiro antes de abrir o instalador."
    }
    $Jogo = $Jogo.Trim().Trim('"')
    if (-not $Jogo) {
        Write-Host 'Procurando o jogo...'
        $achados = @(ProcurarJogo)
        if ($achados.Count -eq 1) { $Jogo = $achados[0] }
        elseif ($achados.Count -gt 1) {
            for ($i = 0; $i -lt $achados.Count; $i++) { Write-Host "  $($i + 1)) $($achados[$i])" }
            $n = 0
            if (-not [int]::TryParse((Read-Host 'Qual deles?'), [ref]$n) -or $n -lt 1 -or $n -gt $achados.Count) { Falha 'escolha invalida' }
            $Jogo = $achados[$n - 1]
        }
        else { $Jogo = "$(Read-Host 'Nao achei. Cole a pasta do jogo (onde fica o RDR2.exe)')".Trim().Trim('"') }
    }
    if (-not $Jogo -or -not (Existe "$Jogo/RDR2.exe")) { Falha "nao ha RDR2.exe em: $Jogo" }
    $Jogo = (Get-Item -LiteralPath $Jogo).FullName.TrimEnd('\', '/')
    Write-Host "Jogo: $Jogo"
    if (Get-Process -Name 'RDR2' -ErrorAction SilentlyContinue) { Falha 'feche o jogo primeiro' }
    try { $t = "$Jogo/umas_teste.tmp"; [IO.File]::WriteAllText($t, ''); [IO.File]::Delete($t) }
    catch { Falha 'sem permissao para gravar na pasta do jogo. Clique com o botao direito no .bat e escolha "Executar como administrador".' }

    $Dados = "$Jogo/UmasRedemption_backup"; $Lista = "$Dados/instalados.txt"

    if ($Desinstalar) {
        if (-not (Existe $Lista)) { Falha 'este instalador nao foi usado nesta pasta' }
        if (-not (Sim 'Remover o mod e restaurar os arquivos anteriores?')) { Write-Host 'Cancelado.'; exit 0 }
        foreach ($f in [IO.File]::ReadAllLines($Lista)) {
            # so mexe em arquivos que fazem parte deste pacote
            if (-not $f -or $f.StartsWith('/') -or $f.Contains('..') -or $f.Contains(':') -or -not (Existe "$Origem/$f")) { continue }
            if (Existe "$Dados/originais/$f") { [IO.File]::Copy("$Dados/originais/$f", "$Jogo/$f", $true) }
            elseif (Existe "$Jogo/$f") { [IO.File]::Delete("$Jogo/$f") }
        }
        $pastas = @(Get-ChildItem -LiteralPath "$Origem/lml" -Directory | ForEach-Object { "$Jogo/lml/$($_.Name)/uma"; "$Jogo/lml/$($_.Name)" }) + "$Jogo/lml"
        foreach ($p in $pastas) {                       # so apaga pastas vazias
            if ([IO.Directory]::Exists($p) -and [IO.Directory]::GetFileSystemEntries($p).Length -eq 0) { [IO.Directory]::Delete($p) }
        }
        [IO.File]::Copy($Lista, "$Lista.removido", $true); [IO.File]::Delete($Lista)
        Write-Host "Mod removido. As copias dos arquivos anteriores continuam em: $Dados" -ForegroundColor Green
        exit 0
    }

    Write-Host 'Conferindo o pacote...'
    $arquivos = New-Object System.Collections.Generic.List[string]
    foreach ($l in [IO.File]::ReadAllLines("$Origem/SHA256SUMS")) {
        if ($l -notmatch '^([0-9a-f]{64}) [ *]\./(.+)$') { continue }
        $h = $Matches[1]; $f = $Matches[2]
        if (-not (Existe "$Origem/$f")) { Falha "falta um arquivo no pacote: $f (o antivirus pode ter removido)" }
        if ((Get-FileHash -LiteralPath "$Origem/$f" -Algorithm SHA256).Hash -ne $h) { Falha "arquivo corrompido no pacote: $f" }
        if ($f -ne 'UmaMenu_linux.sh') { $arquivos.Add($f) }
    }
    if ($arquivos.Count -lt 50) { Falha 'a lista de arquivos do pacote esta incompleta' }

    $vi = [Diagnostics.FileVersionInfo]::GetVersionInfo("$Jogo/RDR2.exe")
    $versao = '{0}.{1}.{2}.{3}' -f $vi.FileMajorPart, $vi.FileMinorPart, $vi.FileBuildPart, $vi.FilePrivatePart
    if ("$($vi.FileVersion)" -match '\d+\.\d+\.\d+\.\d+') { $versao = $Matches[0] }
    Write-Host "Versao do jogo: $versao"
    if ($versao -ne '1.0.1491.50') {
        Write-Host 'AVISO: o mod foi feito para a 1.0.1491.50. Em outra versao a troca de personagem pode nao funcionar.' -ForegroundColor Yellow
        if (-not (Sim 'Continuar mesmo assim?')) { Write-Host 'Cancelado.'; exit 0 }
    }

    $xml = New-Object System.Xml.XmlDocument
    $temXml = Existe "$Jogo/lml/mods.xml"
    if ($temXml) {                                      # confere antes de copiar qualquer coisa
        try { $xml.Load("$Jogo/lml/mods.xml") } catch { Falha 'o lml/mods.xml atual esta com erro; corrija ou renomeie esse arquivo e rode de novo' }
    }

    CriarPasta "$Dados/originais"
    $feitos = @{}
    if (Existe $Lista) { foreach ($f in [IO.File]::ReadAllLines($Lista)) { $feitos[$f] = 1 } }
    foreach ($f in $arquivos) {
        $alvo = "$Jogo/$f"
        if (-not $feitos.ContainsKey($f)) {             # primeira vez: guarda o que existia antes
            if (Existe $alvo) { CriarPasta (Split-Path -Parent "$Dados/originais/$f"); [IO.File]::Copy($alvo, "$Dados/originais/$f", $true) }
            [IO.File]::AppendAllText($Lista, "$f`n", $Utf8); $feitos[$f] = 1
        }
        CriarPasta (Split-Path -Parent $alvo)
        if ($f -eq 'lml/mods.xml' -and $temXml) {       # junta com os outros mods do LML em vez de substituir
            $novo = New-Object System.Xml.XmlDocument; $novo.Load("$Origem/$f")
            foreach ($s in 'Mods', 'LoadOrder') {
                if (-not $xml.DocumentElement.SelectSingleNode($s)) { [void]$xml.DocumentElement.AppendChild($xml.CreateElement($s)) }
            }
            $mods = $xml.DocumentElement.SelectSingleNode('Mods'); $ordem = $xml.DocumentElement.SelectSingleNode('LoadOrder')
            foreach ($m in $novo.DocumentElement.SelectNodes('Mods/Mod')) {
                $v = $mods.SelectNodes('Mod') | Where-Object { $_.GetAttribute('folder') -eq $m.GetAttribute('folder') } | Select-Object -First 1
                if (-not $v) { [void]$mods.AppendChild($xml.ImportNode($m, $true)) }
                elseif ($v.SelectSingleNode('Enabled')) { $v.SelectSingleNode('Enabled').InnerText = 'true' }
            }
            foreach ($m in $novo.DocumentElement.SelectNodes('LoadOrder/Mod')) {
                if (-not ($ordem.SelectNodes('Mod') | Where-Object { $_.InnerText -eq $m.InnerText })) { [void]$ordem.AppendChild($xml.ImportNode($m, $true)) }
            }
            $xml.Save($alvo)
        }
        elseif ($f -eq 'UmaMenu.ini' -and (Existe $alvo)) {   # mantem as suas configuracoes
            CompletarIni "$Origem/$f" $alvo
        }
        else {
            [IO.File]::Copy("$Origem/$f", $alvo, $true)
            # arquivo vindo da internet: sem isto o Windows impede o .NET de carregar as DLLs do Lenny's Mod Loader
            if ($NoWindows) { Unblock-File -LiteralPath $alvo }
        }
    }
    Write-Host "$($arquivos.Count) arquivos instalados. Copia dos anteriores: $Dados/originais" -ForegroundColor Green

    $h = "$Jogo/RampageFiles/Hotkeys.json"
    if (Existe $h) {
        $t = [IO.File]::ReadAllText($h)
        if ($t -match '"Teleport Key": 120' -and $t -match '"Teleport Key Toggle": true') {
            Write-Host 'AVISO: o Rampage tambem usa F9 (teleporte). Mude a tecla no Rampage ou em UmaMenu.ini.' -ForegroundColor Yellow
        }
    }
    if ($NoWindows) {
        $sys = [Environment]::GetFolderPath('System'); $falta = @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll', 'concrt140.dll' | Where-Object { -not (Existe "$sys/$_") })
        if ($falta.Count) { Write-Host 'FALTA o Visual C++ 2015-2022 (x64). Baixe da Microsoft e instale: https://aka.ms/vs/17/release/vc_redist.x64.exe' -ForegroundColor Yellow }
        $net = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction SilentlyContinue
        if (-not $net -or $net.Release -lt 528040) { Write-Host 'FALTA o .NET Framework 4.8. Baixe da Microsoft: https://dotnet.microsoft.com/download/dotnet-framework/net48' -ForegroundColor Yellow }
    }
    Write-Host ''
    Write-Host 'Pronto! Abra o jogo, carregue o save e aperte F9.' -ForegroundColor Green
}
catch { Falha $_.Exception.Message }
