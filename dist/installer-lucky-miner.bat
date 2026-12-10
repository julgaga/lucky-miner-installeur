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
$Inscription = 'https://serveur.tail7d5b8d.ts.net/lucky-inscription'
$Identifiant = ''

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

# ---------- Inscription (installeur générique de la release GitHub) ----------
# Le pote crée son compte dans une petite fenêtre ; la demande part au serveur,
# Julien l'accepte dans son panneau, et l'installeur reçoit alors de quoi relier le
# PC (jeton de la machine, clé Tailscale). On peut fermer et relancer pendant
# l'attente : la demande est gardée dans demande.json.

function Formulaire {
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  [Windows.Forms.Application]::EnableVisualStyles()
  $f = New-Object Windows.Forms.Form
  $f.Text = 'Lucky Miner : creer ton compte'
  $f.ClientSize = New-Object Drawing.Size(380, 300)
  $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.TopMost = $true
  $f.Font = New-Object Drawing.Font('Segoe UI', 10)
  $intro = New-Object Windows.Forms.Label
  $intro.Text = "Cree ton compte pour le panneau de Julien.`nIl servira a suivre et piloter ton PC."
  $intro.SetBounds(16, 12, 350, 42); $f.Controls.Add($intro)
  $champs = @{}
  $y = 62
  foreach ($c in @(@('u', "Nom d'utilisateur", $false), @('m1', 'Mot de passe (8 caracteres ou plus)', $true),
                   @('m2', 'Confirme le mot de passe', $true), @('pc', 'Nom de ce PC', $false))) {
    $l = New-Object Windows.Forms.Label; $l.Text = $c[1]; $l.SetBounds(16, $y, 350, 20); $f.Controls.Add($l)
    $b = New-Object Windows.Forms.TextBox; $b.SetBounds(16, $y + 20, 348, 24); $b.UseSystemPasswordChar = $c[2]
    $f.Controls.Add($b); $champs[$c[0]] = $b; $y += 52
  }
  $champs['pc'].Text = $env:COMPUTERNAME
  $ok = New-Object Windows.Forms.Button; $ok.Text = 'Envoyer la demande'; $ok.SetBounds(200, $y + 4, 164, 30)
  $ok.DialogResult = 'OK'; $f.AcceptButton = $ok; $f.Controls.Add($ok)
  $f.ClientSize = New-Object Drawing.Size(380, ($y + 48))
  if ($f.ShowDialog() -ne 'OK') { return $null }
  return @{ u = $champs['u'].Text.Trim(); m1 = $champs['m1'].Text; m2 = $champs['m2'].Text; pc = $champs['pc'].Text.Trim() }
}

function Prevenir($texte) {
  Add-Type -AssemblyName System.Windows.Forms
  [Windows.Forms.MessageBox]::Show($texte, 'Lucky Miner') | Out-Null
}

function Inscription {
  New-Item -ItemType Directory -Force -Path $Dossier | Out-Null
  $fichier = Join-Path $Dossier 'demande.json'
  Etape 'Creation de ton compte'
  if (Test-Path $fichier) {
    $d = Get-Content $fichier -Raw | ConvertFrom-Json
    Ok 'demande deja envoyee'
  } else {
    while ($true) {
      $v = Formulaire
      if (-not $v) { throw 'Installation annulee.' }
      if ($v.u.Length -lt 3) { Prevenir "Nom d'utilisateur : 3 caracteres au moins."; continue }
      if ($v.m1.Length -lt 8) { Prevenir 'Mot de passe : 8 caracteres au moins.'; continue }
      if ($v.m1 -cne $v.m2) { Prevenir 'Les deux mots de passe sont differents.'; continue }
      $corps = @{ utilisateur = $v.u; mot_de_passe = $v.m1; machine = $(if ($v.pc) { $v.pc } else { $env:COMPUTERNAME }); systeme = 'windows' } | ConvertTo-Json
      try {
        $d = Invoke-RestMethod "$Inscription/demande" -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($corps)) -TimeoutSec 20
      } catch {
        $msg = $null
        try { $msg = ($_.ErrorDetails.Message | ConvertFrom-Json).erreur } catch { }
        if ($msg) { Prevenir $msg; continue }
        throw "Le serveur d'inscription ne repond pas ($Inscription)."
      }
      $d | ConvertTo-Json | Set-Content -LiteralPath $fichier -Encoding UTF8
      Ok 'demande envoyee a Julien'
      break
    }
  }
  Write-Host '    En attente : Julien doit accepter ta demande dans son panneau.' -ForegroundColor Yellow
  Write-Host "    Tu peux laisser cette fenetre ouverte, ou la fermer et relancer l'installeur plus tard." -ForegroundColor Yellow
  while ($true) {
    $r = $null
    try {
      $r = Invoke-RestMethod "$Inscription/demande/$($d.demande)" -Headers @{ Authorization = "Bearer $($d.secret)" } -TimeoutSec 20
    } catch {
      if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) {
        Remove-Item -LiteralPath $fichier -ErrorAction SilentlyContinue
        throw "Demande expiree : relance l'installeur."
      }
    }
    if ($r -and $r.statut -eq 'acceptee') {
      $script:Adresse = $r.adresse; $script:Id = $r.id; $script:Nom = $r.nom; $script:Jeton = $r.jeton
      $script:CleTailscale = $r.cle_tailscale; $script:Identifiant = $r.identifiant
      Write-Host ''
      Ok 'Julien a accepte : installation'
      return
    }
    if ($r -and $r.statut -eq 'refusee') {
      Remove-Item -LiteralPath $fichier -ErrorAction SilentlyContinue
      throw 'Julien a refuse la demande.'
    }
    Write-Host -NoNewline '.'
    Start-Sleep 10
  }
}

function Main {
  Write-Host ''
  Write-Host '  ============================================' -ForegroundColor Yellow
  Write-Host "    Lucky Miner : installation $(if ($Nom.StartsWith('__')) { 'sur ton PC' } else { "pour $Nom" })" -ForegroundColor Yellow
  Write-Host '  ============================================' -ForegroundColor Yellow
  Write-Host '  Ton PC va miner du Bitcoin en solo avec sa carte graphique'
  Write-Host '  (pause automatique pendant les jeux). Tu pourras tout arreter'
  Write-Host '  depuis le panneau, avec ton identifiant et ton mot de passe.'
  if ($Adresse.StartsWith('__')) { Inscription }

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
  # pip écrit ses avertissements sur la sortie d'erreur : avec ErrorActionPreference=Stop,
  # PowerShell 5 les prendrait pour des erreurs. On ne regarde que son code de retour.
  $ErrorActionPreference = 'Continue'
  & $Python -m pip install --quiet --disable-pip-version-check --no-warn-script-location --upgrade pyopencl numpy *> $null
  $codePip = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  if ($codePip -eq 0) { Ok 'installees' } else { Write-Host '    Echec : le minage sur carte graphique ne sera pas possible.' -ForegroundColor Yellow }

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
  Remove-Item -LiteralPath (Join-Path $Dossier 'demande.json') -ErrorAction SilentlyContinue
  if ($Identifiant) {
    Write-Host "  Connecte-toi avec ton nom d'utilisateur « $Identifiant » et ton mot de passe."
    Start-Process $Adresse
  }
  Write-Host '  Pour tout desinstaller : supprime le dossier LuckyMiner et le raccourci'
  Write-Host '  « Lucky Miner » du dossier Demarrage (Win+R, shell:startup).'
}

try { Main } catch {
  Write-Host ''
  Write-Host "  ERREUR : $($_.Exception.Message)" -ForegroundColor Red
  Write-Host '  Envoie une capture de cette fenetre a Julien.'
}
