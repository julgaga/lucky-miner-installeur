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
INSCRIPTION='https://serveur.tail7d5b8d.ts.net/lucky-inscription'
IDENTIFIANT=''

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

# ---------- Inscription (installeur générique de la release GitHub) ----------
# Le pote crée son compte (nom d'utilisateur, mot de passe) ; la demande part au
# serveur, Julien l'accepte dans son panneau, et l'installeur reçoit alors de quoi
# relier le PC (jeton de la machine, clé Tailscale). On peut fermer et relancer
# l'installeur pendant l'attente : la demande est gardée.

champ() {   # champ <clé> : lit un JSON sur l'entrée, affiche la valeur (vide si absente)
  python3 -c 'import json,sys
try: print(json.load(sys.stdin).get(sys.argv[1]) or "")
except Exception: print("")' "$1"
}

graphique() { command -v zenity >/dev/null && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; }
prevenir() { if graphique; then zenity --error --title='Lucky Miner' --text="$1" 2>/dev/null || true; else info "$1"; fi; }

formulaire() {
  if graphique; then
    local r
    r=$(zenity --forms --title='Lucky Miner' --width=420 \
      --text="Crée ton compte pour le panneau de Julien.\nIl servira à suivre et piloter ton PC." \
      --add-entry="Nom d'utilisateur" --add-password='Mot de passe (8 caractères ou plus)' \
      --add-password='Confirme le mot de passe' --add-entry="Nom de ce PC (facultatif)" \
      --separator=$'\x1f' 2>/dev/null) || return 1
    IFS=$'\x1f' read -r UTILISATEUR MDP1 MDP2 MACHINE <<<"$r" || true
  else
    echo
    echo "  Crée ton compte pour le panneau de Julien (il servira à suivre et piloter ton PC)."
    read -rp "  Nom d'utilisateur : " UTILISATEUR </dev/tty
    read -rsp '  Mot de passe (8 caractères ou plus) : ' MDP1 </dev/tty; echo
    read -rsp '  Confirme le mot de passe : ' MDP2 </dev/tty; echo
    read -rp "  Nom de ce PC (Entrée pour « $(hostname) ») : " MACHINE </dev/tty
  fi
  MACHINE="${MACHINE:-$(hostname)}"
}

inscription() {
  command -v python3 >/dev/null || installer python3 python3 python
  mkdir -p "$DOSSIER" && chmod 700 "$DOSSIER"
  local f="$DOSSIER/demande.json" rep e statut
  etape 'Création de ton compte'
  if [ -f "$f" ]; then
    ok 'demande déjà envoyée'
  else
    while :; do
      formulaire || erreur 'installation annulée.'
      if [ "${#UTILISATEUR}" -lt 3 ]; then prevenir "Nom d'utilisateur : 3 caractères au moins."; continue; fi
      if [ "${#MDP1}" -lt 8 ]; then prevenir 'Mot de passe : 8 caractères au moins.'; continue; fi
      if [ "$MDP1" != "$MDP2" ]; then prevenir 'Les deux mots de passe sont différents.'; continue; fi
      rep=$(U="$UTILISATEUR" M="$MDP1" P="$MACHINE" python3 -c 'import json,os
print(json.dumps({"utilisateur": os.environ["U"], "mot_de_passe": os.environ["M"], "machine": os.environ["P"], "systeme": "linux"}))' \
        | curl -sS -m 20 -H 'Content-Type: application/json' --data-binary @- "$INSCRIPTION/demande") \
        || erreur "le serveur d'inscription ne répond pas ($INSCRIPTION)."
      e=$(champ erreur <<<"$rep")
      if [ -n "$e" ]; then prevenir "$e"; continue; fi
      [ -n "$(champ secret <<<"$rep")" ] || erreur "réponse inattendue du serveur : $rep"
      (umask 077; printf '%s' "$rep" > "$f")
      ok 'demande envoyée à Julien'
      break
    done
  fi
  local demande secret
  demande=$(champ demande <"$f"); secret=$(champ secret <"$f")
  info "En attente : Julien doit accepter ta demande dans son panneau."
  info "Tu peux laisser cette fenêtre ouverte, ou la fermer et relancer l'installeur plus tard."
  while :; do
    rep=$(curl -sS -m 20 -H "Authorization: Bearer $secret" "$INSCRIPTION/demande/$demande" 2>/dev/null || echo '{}')
    statut=$(champ statut <<<"$rep")
    case "$statut" in
      acceptee)
        ADRESSE=$(champ adresse <<<"$rep"); ID=$(champ id <<<"$rep"); NOM=$(champ nom <<<"$rep")
        JETON=$(champ jeton <<<"$rep"); CLE_TAILSCALE=$(champ cle_tailscale <<<"$rep"); IDENTIFIANT=$(champ identifiant <<<"$rep")
        ok 'Julien a accepté : installation'
        return ;;
      refusee) rm -f "$f"; erreur 'Julien a refusé la demande.' ;;
      *) if [ "$(champ erreur <<<"$rep")" = 'Demande inconnue.' ]; then rm -f "$f"; erreur "demande expirée : relance l'installeur."; fi ;;
    esac
    printf '.'
    sleep 10
  done
}

[ "$(id -u)" -ne 0 ] || erreur "lance ce script avec ton compte normal, pas en root (il demande sudo quand il faut)."
command -v curl >/dev/null || erreur "curl manque : installe-le puis relance."

echo
printf '  \033[1;33m============================================\033[0m\n'
printf '  \033[1;33m  Lucky Miner : installation %s\033[0m\n' "$([[ "$NOM" == __* ]] && echo 'sur ton PC' || echo "pour $NOM")"
printf '  \033[1;33m============================================\033[0m\n'
echo '  Ton PC va miner du Bitcoin en solo avec sa carte graphique'
echo '  (pause automatique pendant les jeux). Tu pourras tout arrêter'
echo '  depuis le panneau, avec ton identifiant et ton mot de passe.'
echo '  Le mot de passe de ta session (sudo) sera demandé une ou deux fois.'
[[ "$ADRESSE" == __* ]] && inscription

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
# Le chargeur OpenCL (libOpenCL.so.1) : souvent déjà là avec le pilote. On ne bloque jamais ici.
if ! ldconfig -p 2>/dev/null | grep -q 'libOpenCL\.so\.1'; then
  info 'Installation du chargeur OpenCL (ocl-icd), 5 minutes maximum...'
  case "$GESTIONNAIRE" in
    dnf) sudo timeout 300 dnf install -y ocl-icd || info 'ocl-icd non installé, on continue.' ;;
    apt) sudo timeout 300 apt-get install -y ocl-icd-libopencl1 || info 'ocl-icd non installé, on continue.' ;;
    pacman) sudo timeout 300 pacman -S --needed --noconfirm ocl-icd || info 'ocl-icd non installé, on continue.' ;;
  esac
fi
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
rm -f "$DOSSIER/demande.json"
if [ -n "$IDENTIFIANT" ]; then
  echo "  Connecte-toi avec ton nom d'utilisateur « $IDENTIFIANT » et ton mot de passe."
  command -v xdg-open >/dev/null && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && xdg-open "$ADRESSE" >/dev/null 2>&1 &
fi
echo '  Pour tout désinstaller :'
echo '    systemctl --user disable --now lucky-agent'
echo "    rm -rf ~/.local/share/lucky-miner ~/.config/systemd/user/lucky-agent.service"
