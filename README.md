# Lucky Miner : installeur

Installe le Lucky Miner (minage Bitcoin en solo, sur carte graphique, en pause pendant les jeux)
sur le PC d'un pote, relié au panneau de Julien.

1. Télécharge l'installeur de ton système dans la [dernière version](../../releases/latest) :
   - **Windows 10/11** : `installer-lucky-miner.bat`, à lancer d'un double-clic ;
   - **Linux** (Fedora, Ubuntu, Arch…) : `installer-lucky-miner.sh`, à lancer avec
     `bash installer-lucky-miner.sh` (pas en root, il demande sudo lui-même).
2. Une fenêtre te demande de **créer ton compte** (nom d'utilisateur, mot de passe).
   Ta demande part à Julien ; dès qu'il l'accepte, l'installation continue toute seule.
   Tu peux fermer et relancer l'installeur pendant l'attente : ta demande est gardée.
3. À la fin, ton PC mine et tu te connectes au panneau avec ce compte pour le suivre
   et le piloter (carte graphique, processeur, arrêt).

L'installeur ne contient aucun secret ; il installe Tailscale, Python et l'agent du mineur,
qui se met ensuite à jour tout seul. Tout s'arrête depuis le panneau.

Désinstaller :
- Windows : supprimer `%LOCALAPPDATA%\LuckyMiner` et le raccourci « Lucky Miner » de `shell:startup` ;
- Linux : `systemctl --user disable --now lucky-agent && rm -rf ~/.local/share/lucky-miner ~/.config/systemd/user/lucky-agent.service`.

Pour Julien : `./construire.sh` régénère `dist/` depuis les modèles de `~/debian-panel`, puis
`gh release create vX dist/*`.
