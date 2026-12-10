# Lucky Miner : installeur

Installe le Lucky Miner (minage Bitcoin en solo, sur carte graphique, en pause pendant les jeux)
sur le PC d'un pote, relié au panneau de Julien.

1. Télécharge l'installeur de ton système dans la [dernière version](../../releases/latest) :
   - **Windows 10/11** : `installer-lucky-miner.bat`, à lancer d'un double-clic ;
   - **Linux** (Fedora, Ubuntu, Arch…) : `installer-lucky-miner.sh`, à lancer avec
     `bash installer-lucky-miner.sh` (pas en root, il demande sudo lui-même).
2. Quand il le demande, colle le **code d'installation** (`LM1-…`) que Julien t'a envoyé.
   Ce code est personnel : il relie ton PC au réseau privé et au panneau.

L'installeur ne contient aucun secret ; il installe Tailscale, Python et l'agent du mineur,
qui se met ensuite à jour tout seul. Tout s'arrête depuis le panneau.

Désinstaller :
- Windows : supprimer `%LOCALAPPDATA%\LuckyMiner` et le raccourci « Lucky Miner » de `shell:startup` ;
- Linux : `systemctl --user disable --now lucky-agent && rm -rf ~/.local/share/lucky-miner ~/.config/systemd/user/lucky-agent.service`.

Pour Julien : `./construire.sh` régénère `dist/` depuis les modèles de `~/debian-panel`, puis
`gh release create vX dist/*`.
