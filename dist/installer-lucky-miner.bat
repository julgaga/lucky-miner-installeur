@echo off
chcp 65001 >nul
title Installation du Lucky Miner
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText('%~f0'); Invoke-Expression $s.Substring($s.IndexOf('#PS1' + '#') + 5)"
pause
exit /b
#PS1#
# Installeur du Lucky Miner pour un PC de pote (Windows 10/11).
# Généré par le panneau Debian : les valeurs entre __ __ sont remplacées à l'envoi.
# Il installe, si besoin, Tailscale (avec la clé d'invitation) et Python, puis
# l'agent du Lucky Miner dans %LOCALAPPDATA%\LuckyMiner, lancé à chaque ouverture
# de session. Rien d'autre n'est modifié sur le PC.

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

$Adresse = '__ADRESSE__'
$Id = '__ID__'
$Nom = '__NOM__'
$Jeton = '__JETON__'
$CleTailscale = '__CLE_TAILSCALE__'
$VersionPython = '3.13.17'

# Installeur générique (release GitHub) : les valeurs viennent du code d'installation
# que Julien copie depuis le panneau (LM1-…, base64 de « adresse|id|nom|jeton|clé »).
if ($Adresse.StartsWith('__')) {
  Write-Host ''
  Write-Host "  Colle le code d'installation que Julien t'a envoye (il commence par LM1-) :"
  $code = (Read-Host '  >') -replace '\s', ''
  try {
    if (-not $code.StartsWith('LM1-')) { throw 'x' }
    $v = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($code.Substring(4))).Split('|')
    $Adresse, $Id, $Nom, $Jeton, $CleTailscale = $v[0], $v[1], $v[2], $v[3], $v[4]
    if (-not $Adresse.StartsWith('https://') -or -not $Jeton) { throw 'x' }
  } catch {
    Write-Host '  Code invalide (mal copie ?).' -ForegroundColor Red
    exit 1
  }
}

$Dossier = Join-Path $env:LOCALAPPDATA 'LuckyMiner'
$Python = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python313\python.exe'
$PythonW = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python313\pythonw.exe'
$Tailscale = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'

function Etape($texte) { Write-Host ''; Write-Host "==> $texte" -ForegroundColor Cyan }
function Ok($texte) { Write-Host "    OK : $texte" -ForegroundColor Green }

function PanneauJoignable {
  try { Invoke-WebRequest "$Adresse/connexion" -UseBasicParsing -TimeoutSec 8 | Out-Null; return $true } catch { return $false }
}

# Lance un petit script en administrateur (une seule fenêtre de confirmation Windows).
function EnAdmin($script) {
  $tmp = Join-Path $env:TEMP "lucky-admin-$([guid]::NewGuid()).ps1"
  Set-Content -LiteralPath $tmp -Value $script -Encoding UTF8
  try {
    Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$tmp`""
  } finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
}

function Main {
  Write-Host ''
  Write-Host '  ============================================' -ForegroundColor Yellow
  Write-Host "    Lucky Miner : installation pour $Nom" -ForegroundColor Yellow
  Write-Host '  ============================================' -ForegroundColor Yellow
  Write-Host '  Ton PC va miner du Bitcoin en solo avec sa carte graphique'
  Write-Host '  (pause automatique pendant les jeux). Tu pourras tout arreter'
  Write-Host '  depuis le panneau, avec ton identifiant et ton mot de passe.'

  # 1. Tailscale : le réseau privé qui relie ton PC au serveur.
  Etape 'Reseau prive (Tailscale)'
  if (PanneauJoignable) {
    Ok 'le serveur est deja joignable'
  } else {
    if (-not $CleTailscale) { throw "Pas de cle d'invitation Tailscale dans cet installeur : demande-en un nouveau." }
    $admin = ''
    if (-not (Test-Path $Tailscale)) {
      Write-Host '    Telechargement de Tailscale...'
      $msi = Join-Path $env:TEMP 'tailscale-setup.msi'
      Invoke-WebRequest 'https://pkgs.tailscale.com/stable/tailscale-setup-latest-amd64.msi' -OutFile $msi -UseBasicParsing
      $admin += "Start-Process msiexec.exe -Wait -ArgumentList '/i `"$msi`" /quiet /norestart'`r`n"
    } else {
      Write-Host "    Tailscale est deja installe, mais pas relie a ce serveur." -ForegroundColor Yellow
      Write-Host "    Le relier le deconnecte de ton reseau Tailscale actuel." -ForegroundColor Yellow
      $r = Read-Host '    Continuer ? (o/n)'
      if ($r -notmatch '^[oOyY]') { throw 'Installation annulee.' }
    }
    $admin += "& '$Tailscale' up --authkey=$CleTailscale --unattended --hostname=lucky-$Id --reset`r`n"
    Write-Host '    Windows va demander une autorisation (administrateur) : accepte.'
    EnAdmin $admin
    for ($i = 0; $i -lt 30 -and -not (PanneauJoignable); $i++) { Start-Sleep 2 }
    if (-not (PanneauJoignable)) { throw "Le serveur reste injoignable par Tailscale. Envoie une capture de cette fenetre." }
    Ok 'relie au serveur'
  }

  # 2. Python (installation pour toi seul, sans droits administrateur).
  Etape "Python $VersionPython"
  if (Test-Path $Python) {
    Ok 'deja installe'
  } else {
    $exe = Join-Path $env:TEMP "python-$VersionPython-amd64.exe"
    Write-Host '    Telechargement de Python (environ 30 Mo)...'
    Invoke-WebRequest "https://www.python.org/ftp/python/$VersionPython/python-$VersionPython-amd64.exe" -OutFile $exe -UseBasicParsing
    Start-Process $exe -Wait -ArgumentList '/quiet InstallAllUsers=0 Include_launcher=0 Include_test=0 PrependPath=0 Shortcuts=0'
    if (-not (Test-Path $Python)) { throw "Python ne s'est pas installe." }
    Ok 'installe'
  }

  # 3. Bibliothèques de calcul sur carte graphique.
  Etape 'Bibliotheques de calcul (pyopencl, numpy)'
  & $Python -m pip install --quiet --disable-pip-version-check --upgrade pyopencl numpy 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) { Ok 'installees' } else { Write-Host '    Echec : le minage sur carte graphique ne sera pas possible.' -ForegroundColor Yellow }

  # 4. L'agent du Lucky Miner.
  Etape "Lucky Miner dans $Dossier"
  New-Item -ItemType Directory -Force -Path $Dossier | Out-Null
  # Un agent déjà lancé (réinstallation) est arrêté, avec ses mineurs.
  Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -and $_.CommandLine -like "*$Dossier*" -and $_.CommandLine -like '*lucky_*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  $conf = @{ panneau = $Adresse; id = $Id; jeton = $Jeton } | ConvertTo-Json
  [IO.File]::WriteAllText((Join-Path $Dossier 'agent.json'), $conf, (New-Object Text.UTF8Encoding $false))
  foreach ($f in 'lucky_agent.py', 'lucky_miner.py', 'lucky_gpu.py') {
    Invoke-WebRequest "$Adresse/api/agent/fichier/$f" -Headers @{ Authorization = "Bearer $Jeton" } -OutFile (Join-Path $Dossier $f) -UseBasicParsing
  }
  Ok 'fichiers telecharges'

  # 5. Lancement à chaque ouverture de session (raccourci dans Démarrage), puis tout de suite.
  $raccourci = Join-Path ([Environment]::GetFolderPath('Startup')) 'Lucky Miner.lnk'
  $l = (New-Object -ComObject WScript.Shell).CreateShortcut($raccourci)
  $l.TargetPath = $PythonW
  $l.Arguments = "`"$Dossier\lucky_agent.py`""
  $l.WorkingDirectory = $Dossier
  $l.Description = 'Lucky Miner (agent)'
  $l.Save()
  Start-Process $PythonW -ArgumentList "`"$Dossier\lucky_agent.py`"" -WorkingDirectory $Dossier
  Ok 'lance, et relance a chaque ouverture de session'

  Etape 'Verification'
  Start-Sleep 25
  Get-Content (Join-Path $Dossier 'agent.log') -Tail 6 -ErrorAction SilentlyContinue
  Write-Host ''
  Write-Host "  C'est fini ! Ton PC apparait dans le panneau : $Adresse" -ForegroundColor Green
  Write-Host '  Pour tout desinstaller : supprime le dossier LuckyMiner et le raccourci'
  Write-Host '  « Lucky Miner » du dossier Demarrage (Win+R, shell:startup).'
}

try { Main } catch {
  Write-Host ''
  Write-Host "  ERREUR : $($_.Exception.Message)" -ForegroundColor Red
  Write-Host '  Envoie une capture de cette fenetre a Julien.'
}
