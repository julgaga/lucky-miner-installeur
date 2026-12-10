#!/usr/bin/env bash
# Installeur du Lucky Miner pour un PC de pote sous Linux (Fedora, Debian/Ubuntu, Arch).
# Généré par le panneau Debian : les valeurs entre __ __ sont remplacées à l'envoi.
# Il installe, si besoin, Tailscale (avec la clé d'invitation), le pilote OpenCL de la
# carte graphique et un environnement Python à part, puis l'agent du Lucky Miner dans
# ~/.local/share/lucky-miner, lancé par un service systemd utilisateur (lucky-agent).
# À lancer avec : bash installer-lucky-miner….sh   (pas en root : il demande sudo lui-même)

set -euo pipefail

ADRESSE='__ADRESSE__'
ID='__ID__'
NOM='__NOM__'
JETON='__JETON__'
CLE_TAILSCALE='__CLE_TAILSCALE__'

# Installeur générique (release GitHub) : les valeurs viennent du code d'installation
# que Julien copie depuis le panneau (LM1-…, base64 de « adresse|id|nom|jeton|clé »).
if [[ "$ADRESSE" == __* ]]; then
  echo
  echo "  Colle le code d'installation que Julien t'a envoyé (il commence par LM1-) :"
  read -rp '  > ' CODE </dev/tty
  CODE="${CODE//[[:space:]]/}"
  [[ "$CODE" == LM1-* ]] || { echo "  Code invalide."; exit 1; }
  IFS='|' read -r ADRESSE ID NOM JETON CLE_TAILSCALE <<<"$(printf '%s' "${CODE#LM1-}" | base64 -d 2>/dev/null)" || true
  [[ "$ADRESSE" == https://* && -n "$ID" && -n "$JETON" ]] || { echo "  Code invalide (mal copié ?)."; exit 1; }
fi

DOSSIER="$HOME/.local/share/lucky-miner"
VENV="$DOSSIER/venv"
SERVICE="$HOME/.config/systemd/user/lucky-agent.service"

etape() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()    { printf '    \033[32mOK : %s\033[0m\n' "$*"; }
info()  { printf '    \033[33m%s\033[0m\n' "$*"; }
erreur() {
  printf '\n  \033[1;31mERREUR : %s\033[0m\n' "$*"
  echo '  Envoie une capture de ce terminal à Julien.'
  exit 1
}
trap 'erreur "la commande « $BASH_COMMAND » a échoué (ligne $LINENO)."' ERR

panneau_joignable() { curl -fsS -m 8 -o /dev/null "$ADRESSE/connexion" 2>/dev/null; }

if command -v dnf >/dev/null; then GESTIONNAIRE=dnf
elif command -v apt-get >/dev/null; then GESTIONNAIRE=apt
elif command -v pacman >/dev/null; then GESTIONNAIRE=pacman
else GESTIONNAIRE=; fi

installer() {   # installer <paquet dnf> <paquet apt> <paquet pacman>
  case "$GESTIONNAIRE" in
    dnf) sudo dnf install -y "$1" ;;
    apt) sudo apt-get install -y "$2" ;;
    pacman) sudo pacman -S --needed --noconfirm "$3" ;;
    *) return 1 ;;
  esac
}

[ "$(id -u)" -ne 0 ] || erreur "lance ce script avec ton compte normal, pas en root (il demande sudo quand il faut)."
command -v curl >/dev/null || erreur "curl manque : installe-le puis relance."

echo
printf '  \033[1;33m============================================\033[0m\n'
printf '  \033[1;33m  Lucky Miner : installation pour %s\033[0m\n' "$NOM"
printf '  \033[1;33m============================================\033[0m\n'
echo '  Ton PC va miner du Bitcoin en solo avec sa carte graphique'
echo '  (pause automatique pendant les jeux). Tu pourras tout arrêter'
echo '  depuis le panneau, avec ton identifiant et ton mot de passe.'
echo '  Le mot de passe de ta session (sudo) sera demandé une ou deux fois.'

# 1. Tailscale : le réseau privé qui relie ton PC au serveur.
etape 'Réseau privé (Tailscale)'
if panneau_joignable; then
  ok 'le serveur est déjà joignable'
else
  [ -n "$CLE_TAILSCALE" ] || erreur "pas de clé d'invitation Tailscale dans cet installeur : demande-en un nouveau."
  if ! command -v tailscale >/dev/null; then
    info 'Installation de Tailscale...'
    curl -fsSL https://tailscale.com/install.sh | sh
  elif sudo tailscale status >/dev/null 2>&1; then
    info 'Tailscale est déjà installé et connecté à un autre réseau.'
    info 'Le relier au serveur le déconnecte de ton réseau Tailscale actuel.'
    read -rp '    Continuer ? (o/n) ' r
    [[ "$r" =~ ^[oOyY] ]] || erreur 'installation annulée.'
  fi
  sudo systemctl enable --now tailscaled
  sudo tailscale up --auth-key="$CLE_TAILSCALE" --hostname="lucky-$ID" --reset
  for _ in $(seq 30); do panneau_joignable && break; sleep 2; done
  panneau_joignable || erreur 'le serveur reste injoignable par Tailscale.'
  ok 'relié au serveur'
fi

# 2. Pilote OpenCL : ce qui permet de calculer sur la carte graphique.
etape 'Carte graphique (OpenCL)'
fabricants=$(cat /sys/class/drm/card[0-9]*/device/vendor 2>/dev/null | sort -u || true)
if [ -z "$(ls /etc/OpenCL/vendors/ 2>/dev/null)" ]; then
  if grep -q 0x10de <<<"$fabricants"; then
    info 'Carte NVIDIA : il faut le pilote NVIDIA officiel (sur Fedora : RPM Fusion,'
    info 'paquets akmod-nvidia et xorg-x11-drv-nvidia-cuda), puis relancer ce script.'
    info 'Avec le pilote libre (nouveau), le minage sur carte graphique est impossible.'
  elif grep -q 0x1002 <<<"$fabricants"; then
    info 'Carte AMD : installation du pilote OpenCL (ROCm)...'
    installer rocm-opencl rocm-opencl-icd-loader rocm-opencl-runtime || info "échec : à installer à la main."
  elif grep -q 0x8086 <<<"$fabricants"; then
    info 'Carte Intel : installation du pilote OpenCL...'
    installer intel-compute-runtime intel-opencl-icd intel-compute-runtime || info "échec : à installer à la main."
  else
    info 'Aucune carte graphique reconnue.'
  fi
fi
installer ocl-icd ocl-icd-libopencl1 ocl-icd >/dev/null 2>&1 || true
if [ -n "$(ls /etc/OpenCL/vendors/ 2>/dev/null)" ]; then ok "pilote présent ($(ls /etc/OpenCL/vendors/ | tr '\n' ' '))"
else info 'pas de pilote OpenCL : seul le minage sur processeur sera possible.'; fi

# 3. Python à part (dans le dossier du Lucky Miner) et bibliothèques de calcul.
etape 'Python et bibliothèques de calcul (pyopencl, numpy)'
command -v python3 >/dev/null || installer python3 python3 python
python3 -m venv --help >/dev/null 2>&1 || installer python3 python3-venv python
mkdir -p "$DOSSIER"
# Un agent déjà lancé (réinstallation) est arrêté, avec ses mineurs.
systemctl --user stop lucky-agent.service 2>/dev/null || true
[ -x "$VENV/bin/python" ] || python3 -m venv "$VENV"
"$VENV/bin/python" -m pip install --quiet --disable-pip-version-check --upgrade pip pyopencl numpy
ok "installées ($("$VENV/bin/python" --version))"

# 4. L'agent du Lucky Miner.
etape "Lucky Miner dans $DOSSIER"
umask 077
printf '{"panneau": "%s", "id": "%s", "jeton": "%s"}\n' "$ADRESSE" "$ID" "$JETON" > "$DOSSIER/agent.json"
for f in lucky_agent.py lucky_miner.py lucky_gpu.py; do
  curl -fsS -m 30 -H "Authorization: Bearer $JETON" -o "$DOSSIER/$f" "$ADRESSE/api/agent/fichier/$f"
done
ok 'fichiers téléchargés'

# 5. Service systemd utilisateur, lancé au démarrage du PC (même sans ouvrir de session).
etape 'Lancement automatique'
mkdir -p "$(dirname "$SERVICE")"
cat > "$SERVICE" <<EOF
[Unit]
Description=Lucky Miner (agent)
After=network-online.target

[Service]
WorkingDirectory=$DOSSIER
ExecStart=$VENV/bin/python $DOSSIER/lucky_agent.py
Restart=always
RestartSec=30
Nice=10

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now lucky-agent.service
loginctl enable-linger "$USER" 2>/dev/null || sudo loginctl enable-linger "$USER" || info 'linger refusé : le minage démarrera à ta connexion.'
ok 'lancé, et relancé à chaque démarrage'

etape 'Vérification'
sleep 25
journalctl --user -u lucky-agent -n 6 --no-pager -o cat || true
echo
printf "  \033[1;32mC'est fini ! Ton PC apparaît dans le panneau : %s\033[0m\n" "$ADRESSE"
echo '  Pour tout désinstaller :'
echo '    systemctl --user disable --now lucky-agent'
echo "    rm -rf ~/.local/share/lucky-miner ~/.config/systemd/user/lucky-agent.service"
