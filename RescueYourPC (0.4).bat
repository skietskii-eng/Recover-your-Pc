@echo off
title RescueYourPC
set "SELF=%~f0"
fltmc >nul 2>&1
if errorlevel 1 (
    powershell -NoProfile -Command "Start-Process -FilePath $env:SELF -Verb RunAs"
    exit /b
)
mode con: cols=90 lines=48
powershell -NoProfile -Command "iex ((Get-Content -Raw -LiteralPath $env:SELF) -split '#PS#')[-1]"
if errorlevel 1 pause
exit /b
#PS#
$bad = '\\windows\\(resources|system)\\(themes\\)?(explorer|svchost|spoolsv|icsys\.icn)\.exe|\\windows\\system32\\explorer\.exe|\\windows\\svchost\.exe|\\(mrsys|icsys\.icn)\.exe'
$rel = Join-Path ([Environment]::GetFolderPath('Desktop')) 'suspeitos.txt'
try { $Host.UI.RawUI.BufferSize = New-Object Management.Automation.Host.Size(90, 3000) } catch {}

Clear-Host
Write-Host ""
Write-Host "  [1] Portugues (BR)"
Write-Host "  [2] English"
do { $l = Read-Host "  Idioma / Language" } while ($l -ne '1' -and $l -ne '2')
$en = $l -eq '2'
$sim = if ($en) { 'Y' } else { 'S' }
function T($pt, $ing) { if ($en) { $ing } else { $pt } }

function Drives { [IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -ne 'Network' } }
function Titulo($t) { Write-Host ""; Write-Host "  >> $t" -ForegroundColor Yellow }

function Arquivos-Falsos {
    foreach ($d in Drives) {
        $r = $d.Name
        foreach ($f in 'svchost.exe','spoolsv.exe','Themes\explorer.exe','Themes\icsys.icn.exe') { "${r}Windows\Resources\$f" }
        foreach ($f in 'svchost.exe','spoolsv.exe','explorer.exe','icsys.icn.exe') { "${r}Windows\System\$f" }
        foreach ($u in Get-ChildItem -LiteralPath "${r}Users" -Directory -Force -ErrorAction SilentlyContinue) {
            foreach ($f in 'Local\icsys.icn.exe','Local\mrsys.exe','Roaming\mrsys.exe') { "$($u.FullName)\AppData\$f" }
        }
    }
}

function Remover {
    Titulo (T "Removendo o TJprojMain (3 passagens)" "Removing TJprojMain (3 passes)")
    foreach ($n in 1..3) {
        Write-Host (T "  Passagem $n de 3..." "  Pass $n of 3...")
        Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -match $bad } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Get-ScheduledTask | Where-Object { ($_.Actions.Execute -join ' ') -match $bad } |
            Unregister-ScheduledTask -Confirm:$false
        foreach ($h in 'HKLM:\SOFTWARE','HKLM:\SOFTWARE\WOW6432Node','HKCU:\Software') {
            foreach ($s in 'Run','RunOnce') {
                $k = "$h\Microsoft\Windows\CurrentVersion\$s"
                $i = Get-Item $k -ErrorAction SilentlyContinue
                if ($i) { foreach ($v in $i.GetValueNames()) {
                    if ([string]$i.GetValue($v) -match $bad) { Remove-ItemProperty -Path $k -Name $v }
                } }
            }
            Get-ChildItem "$h\Microsoft\Active Setup\Installed Components" -ErrorAction SilentlyContinue |
                Where-Object { [string]$_.GetValue('StubPath') -match $bad } |
                ForEach-Object { Remove-Item -LiteralPath $_.PSPath -Recurse -Force }
        }
        foreach ($a in Arquivos-Falsos) {
            if (Test-Path -LiteralPath $a) { Remove-Item -LiteralPath $a -Force -ErrorAction SilentlyContinue }
        }
        Start-Sleep 2
    }
    $resto = @(Arquivos-Falsos | Where-Object { Test-Path -LiteralPath $_ })
    if ($resto.Count) {
        $resto | ForEach-Object { Write-Host (T "  AINDA EXISTE: $_" "  STILL THERE: $_") -ForegroundColor Red }
        Write-Host (T "  Reinicie no Modo de Seguranca e tente de novo." "  Restart in Safe Mode and try again.")
    } else { Write-Host (T "  Arquivos conhecidos nao encontrados." "  Known files not found.") -ForegroundColor Green }
}

function Escanear {
    Titulo (T "Escaneando arquivos .exe (pode demorar)" "Scanning .exe files (may take a while)")
    $enc = [Text.Encoding]::GetEncoding(28591)
    $buf = New-Object byte[] 1048576
    $achados = @(); $erros = 0; $total = 0
    foreach ($d in Drives) {
        Write-Host (T "  Verificando $($d.Name) ..." "  Checking $($d.Name) ...")
        Get-ChildItem -LiteralPath $d.Name -Recurse -Force -File -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                $s = [IO.File]::Open($_.FullName, 'Open', 'Read', 'ReadWrite')
                try { $n = $s.Read($buf, 0, $buf.Length) } finally { $s.Close() }
                $total++
                if ($enc.GetString($buf, 0, $n).Replace("`0", '').Contains('TJprojMain')) {
                    $achados += $_.FullName
                    Write-Host (T "  SUSPEITO: $($_.FullName)" "  SUSPICIOUS: $($_.FullName)") -ForegroundColor Red
                }
            } catch { $erros++ }
        }
    }
    $achados | Set-Content -LiteralPath $rel -Encoding UTF8
    Write-Host (T "  Lidos: $total | Suspeitos: $($achados.Count) | Nao lidos: $erros" "  Read: $total | Suspicious: $($achados.Count) | Unreadable: $erros")
    Write-Host (T "  Lista salva em: $rel" "  List saved to: $rel")
}

function Lixeira {
    Titulo (T "Programas e scripts na lixeira" "Programs and scripts in the Recycle Bin")
    $lixo = @(foreach ($d in Drives) {
        Get-ChildItem -LiteralPath (Join-Path $d.Name '$Recycle.Bin') -Recurse -Force -File -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -like '*\$R*' -and '.exe','.scr','.com','.pif','.bat','.cmd','.vbs','.js' -contains $_.Extension }
    })
    if (-not $lixo.Count) { Write-Host (T "  Nada encontrado." "  Nothing found.") -ForegroundColor Green; return }
    $lixo | ForEach-Object { Write-Host "  $($_.FullName)" }
    if ((Read-Host (T "  Apagar PARA SEMPRE esses $($lixo.Count) arquivos? (S/N)" "  PERMANENTLY delete these $($lixo.Count) files? (Y/N)")) -eq $sim) {
        $lixo | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
        Write-Host (T "  Concluido." "  Done.") -ForegroundColor Green
    }
}

function Defender {
    Titulo (T "Verificacao offline do Microsoft Defender" "Microsoft Defender offline scan")
    Write-Host (T "  O PC vai REINICIAR. Salve seus trabalhos antes." "  The PC will RESTART. Save your work first.")
    if ((Read-Host (T "  Continuar? (S/N)" "  Continue? (Y/N)")) -eq $sim) {
        try { Start-MpWDOScan -ErrorAction Stop }
        catch { Write-Host (T "  Nao foi possivel iniciar o Defender: $_" "  Could not start Defender: $_") -ForegroundColor Red }
    }
}

function Gravar($k, $n, $v) {
    if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
    Set-ItemProperty -Path $k -Name $n -Value $v -Type DWord
}

function Proteger {
    Titulo (T "Reforcando a seguranca" "Hardening security")
    try { Set-NetFirewallProfile -All -Enabled True -ErrorAction Stop; Write-Host (T "  Firewall ligado." "  Firewall enabled.") }
    catch { Write-Host (T "  Falha no firewall: $_" "  Firewall failed: $_") -ForegroundColor Red }
    Gravar 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' NoDriveTypeAutoRun 255
    Write-Host (T "  AutoRun de pendrives desativado." "  USB AutoRun disabled.")
    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Gravar $adv HideFileExt 0
    Gravar $adv Hidden 1
    Write-Host (T "  Extensoes e arquivos ocultos visiveis." "  Extensions and hidden files are now visible.")
}

function Antivirus {
    Titulo (T "Atualizando o Defender e fazendo verificacao rapida" "Updating Defender and running a quick scan")
    try {
        Update-MpSignature -ErrorAction Continue
        Start-MpScan -ScanType QuickScan -ErrorAction Stop
        Write-Host (T "  Terminado. Veja o resultado em Seguranca do Windows." "  Finished. See the result in Windows Security.")
    } catch { Write-Host (T "  Defender indisponivel: $_" "  Defender unavailable: $_") -ForegroundColor Red }
}

function Reparar {
    Titulo (T "Reparando arquivos do Windows (demora)" "Repairing Windows files (slow)")
    DISM /Online /Cleanup-Image /RestoreHealth
    sfc /scannow
}

function Turbo {
    Titulo (T "Modo jogo" "Game mode")
    powercfg /setactive SCHEME_MIN
    if ($LASTEXITCODE -eq 0) { Write-Host (T "  Energia: alto desempenho." "  Power plan: high performance.") }
    else { Write-Host (T "  Este PC nao tem o plano de alto desempenho." "  This PC has no high performance plan.") }
    Gravar 'HKCU:\Software\Microsoft\GameBar' AutoGameModeEnabled 1
    Gravar 'HKCU:\System\GameConfigStore' GameDVR_Enabled 0
    Gravar 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' AppCaptureEnabled 0
    Write-Host (T "  Modo de Jogo ligado e gravacao em segundo plano desligada." "  Game Mode on, background recording off.")
}

function Desfazer {
    Titulo (T "Voltando ao normal" "Restoring normal settings")
    powercfg /setactive SCHEME_BALANCED
    Gravar 'HKCU:\System\GameConfigStore' GameDVR_Enabled 1
    Gravar 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' AppCaptureEnabled 1
    Write-Host (T "  Energia equilibrada e gravacao reativada." "  Balanced power plan and recording restored.")
}

function Temporarios {
    Titulo (T "Limpando arquivos temporarios" "Cleaning temporary files")
    if ((Read-Host (T "  Feche os programas. Continuar? (S/N)" "  Close your programs. Continue? (Y/N)")) -ne $sim) { return }
    foreach ($t in $env:TEMP, "$env:windir\Temp") {
        Get-ChildItem -LiteralPath $t -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host (T "  Concluido." "  Done.")
}

function Cacar {
    Titulo (T "Cacando processos suspeitos (aguarde)" "Hunting suspicious processes (please wait)")
    $antes = @{}
    Get-Process | ForEach-Object { $antes[$_.Id] = $_.CPU }
    Start-Sleep 3
    $cpu = @{}
    Get-Process | Where-Object { $_.Id -ne 0 } | ForEach-Object { $cpu[$_.Id] = [math]::Round(($_.CPU - $antes[$_.Id]) / 3 / [Environment]::ProcessorCount * 100) }
    $inicio = @(Get-CimInstance Win32_StartupCommand | ForEach-Object { $_.Command })
    $inicio += @(Get-ScheduledTask | ForEach-Object { $_.Actions.Execute })
    $inicio = [Environment]::ExpandEnvironmentVariables(($inicio -join "`n")).ToLower()
    $sistema = 'svchost.exe','spoolsv.exe','lsass.exe','csrss.exe','winlogon.exe','services.exe','smss.exe','wininit.exe','taskhostw.exe','dwm.exe','explorer.exe'
    $lista = @(foreach ($pr in Get-CimInstance Win32_Process) {
        $c = $pr.ExecutablePath
        if (-not $c) { continue }
        $motivos = @()
        $assinado = (Get-AuthenticodeSignature -LiteralPath $c).Status -eq 'Valid'
        if ($sistema -contains $pr.Name) {
            $certo = "$env:windir\System32", "$env:windir\SysWOW64"
            if ($pr.Name -eq 'explorer.exe') { $certo = "$env:windir", "$env:windir\SysWOW64" }
            if ($certo -notcontains (Split-Path $c)) { $motivos += (T "finge ser do Windows (pasta errada)" "poses as Windows (wrong folder)") }
        }
        if ($c -match $bad) { $motivos += (T "caminho usado pelo TJprojMain" "path used by TJprojMain") }
        if (-not $assinado -and $c -match '\\(AppData|Temp|ProgramData|Users\\Public|\$Recycle\.Bin)\\') { $motivos += (T "sem assinatura em pasta de risco" "unsigned in a risky folder") }
        if ($pr.Name -match '\.(pdf|docx?|jpe?g|png|mp4|txt)\.exe$') { $motivos += (T "extensao dupla" "double extension") }
        if (-not $motivos.Count) { continue }
        if ($inicio.Contains($c.ToLower())) { $motivos += (T "inicia sozinho" "starts automatically") }
        if ($cpu[[int]$pr.ProcessId] -ge 25) { $motivos += "CPU $($cpu[[int]$pr.ProcessId])%" }
        [pscustomobject]@{ Id = [int]$pr.ProcessId; Caminho = $c; Motivos = $motivos -join ', '; Assinado = $assinado }
    })
    Write-Host (T "  Maiores consumidores de CPU agora:" "  Top CPU users right now:") -ForegroundColor DarkGray
    $cpu.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 3 | ForEach-Object {
        Write-Host "    PID $($_.Key)  $((Get-Process -Id $_.Key -ErrorAction SilentlyContinue).Name)  $($_.Value)%"
    }
    if (-not $lista.Count) { Write-Host (T "  Nenhum processo suspeito por estas regras." "  No suspicious process found by these rules.") -ForegroundColor Green; return }
    foreach ($x in $lista) {
        Write-Host "  [PID $($x.Id)] $($x.Caminho)" -ForegroundColor Red
        Write-Host "      $($x.Motivos)" -ForegroundColor Yellow
    }
    $id = Read-Host (T "  Digite um PID para por em quarentena (ENTER = nenhum)" "  Type a PID to quarantine (ENTER = none)")
    $alvo = $lista | Where-Object { "$($_.Id)" -eq $id } | Select-Object -First 1
    if (-not $alvo) { return }
    if ($alvo.Assinado) { Write-Host (T "  Arquivo com assinatura valida: nao vou mover. Verifique no antivirus." "  Validly signed file: not moving it. Check it with your antivirus."); return }
    if ((Read-Host (T "  Encerrar e mover o arquivo? (S/N)" "  Kill and move the file? (Y/N)")) -ne $sim) { return }
    $q = "$env:SystemDrive\RescueQuarentena"
    New-Item -ItemType Directory -Path $q -Force | Out-Null
    Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -eq $alvo.Caminho } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep 1
    try {
        $novo = Join-Path $q ("{0}_{1}.vir" -f (Get-Date -Format 'yyyyMMddHHmmss'), (Split-Path $alvo.Caminho -Leaf))
        Move-Item -LiteralPath $alvo.Caminho -Destination $novo -Force -ErrorAction Stop
        Add-Content "$q\registro.txt" "$novo <= $($alvo.Caminho)"
        Write-Host (T "  Movido para $novo" "  Moved to $novo") -ForegroundColor Green
    } catch { Write-Host (T "  Nao foi possivel mover: $_" "  Could not move: $_") -ForegroundColor Red }
}

function Borda { Write-Host ("  +" + ('=' * 80) + "+") -ForegroundColor DarkCyan }
function Caixa($txt, $cor = 'Gray') {
    Write-Host "  |" -ForegroundColor DarkCyan -NoNewline
    Write-Host ("  {0,-78}" -f $txt) -ForegroundColor $cor -NoNewline
    Write-Host "|" -ForegroundColor DarkCyan
}
function Linha($a, $b) { Caixa ("{0,-40}{1}" -f $a, $b) 'White' }

do {
    Clear-Host
    Write-Host @'
       ___                   __   __            ___  ___
      | _ \___ ___ __ _  _ __\ \ / /__ _  _ _ _| _ \/ __|
      |   / -_|_-</ _| || / -_) V / _ \ || | '_|  _/ (__
      |_|_\___/__/\__|\_,_\___||_|\___/\_,_|_| |_|  \___|
'@ -ForegroundColor Cyan
    Borda
    Caixa "v2.0  |  PC: $env:COMPUTERNAME  |  $(Get-Date -Format 'dd/MM/yyyy HH:mm')" 'DarkGray'
    Borda
    Caixa "[ VIRUS ]" 'Red'
    Linha (T "[1] Remover TJprojMain" "[1] Remove TJprojMain") (T "[2] Escanear arquivos .exe" "[2] Scan .exe files")
    Linha (T "[3] Limpar lixeira (programas)" "[3] Clean Recycle Bin (programs)") (T "[4] Fazer tudo (1+2+3)" "[4] Do everything (1+2+3)")
    Linha (T "[5] Defender offline (reinicia)" "[5] Defender offline (restarts)") (T "[6] Ver lista de suspeitos" "[6] View suspicious list")
    Linha (T "[14] Cacar processos suspeitos" "[14] Hunt suspicious processes") ""
    Borda
    Caixa (T "[ SEGURANCA ]" "[ SECURITY ]") 'Green'
    Linha (T "[7] Reforcar protecoes" "[7] Harden protections") (T "[8] Verificacao rapida do Defender" "[8] Defender quick scan")
    Linha (T "[9] Reparar o Windows" "[9] Repair Windows") ""
    Borda
    Caixa (T "[ DESEMPENHO ]" "[ PERFORMANCE ]") 'Yellow'
    Linha (T "[10] Modo jogo (FPS)" "[10] Game mode (FPS)") (T "[11] Desfazer modo jogo" "[11] Undo game mode")
    Linha (T "[12] Limpar temporarios" "[12] Clean temp files") (T "[13] Programas que iniciam com o PC" "[13] Startup programs")
    Borda
    Caixa (T "[0] Sair" "[0] Exit") 'DarkGray'
    Borda
    $op = Read-Host (T "  Escolha uma opcao" "  Choose an option")
    switch ($op) {
        '1' { Remover }
        '2' { Escanear }
        '3' { Lixeira }
        '4' { Remover; Escanear; Lixeira }
        '5' { Defender }
        '6' { if (Test-Path -LiteralPath $rel) { notepad $rel } else { Write-Host (T "  Rode a opcao 2 primeiro." "  Run option 2 first.") } }
        '7' { Proteger }
        '8' { Antivirus }
        '9' { Reparar }
        '10' { Turbo }
        '11' { Desfazer }
        '12' { Temporarios }
        '13' { Start-Process 'ms-settings:startupapps' }
        '14' { Cacar }
    }
    if ($op -ne '0') { Write-Host ""; Read-Host (T "  Pressione ENTER para voltar ao menu" "  Press ENTER to return to the menu") | Out-Null }
} while ($op -ne '0')
