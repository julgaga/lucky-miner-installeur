#!/usr/bin/env bash
# Régénère les installeurs génériques (sans aucun secret) à partir des modèles du panneau.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p dist
node -e '
const P = require(process.env.HOME + "/debian-panel/potes.js")({
  ICI: process.env.HOME + "/debian-panel", MAISON: process.env.HOME,
  lireJson: (f, d) => { try { return JSON.parse(require("fs").readFileSync(f, "utf8")); } catch { return d; } }, repondreJson: () => {}, lireCorps: async () => ({}), ErreurPanneau: Error });
const fs = require("fs");
for (const s of ["windows", "linux"]) {
  const f = P.installeur(null, s);
  fs.writeFileSync("dist/" + f.nom, f.contenu, { mode: 0o755 });
  console.log("dist/" + f.nom);
}'
# Garde-fou : aucun jeton ni clé dans ce qui sera publié.
! grep -El "tskey-|[0-9a-f]{64}" dist/* || { echo "SECRET DÉTECTÉ, rien n'est publié"; exit 1; }
