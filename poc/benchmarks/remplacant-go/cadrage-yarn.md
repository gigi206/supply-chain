# yarn 2+ exécuté au prefetch : cadrage et prédictions

Écrit le 2026-12-04 à 15:57:56Z (`date -u`), avant tout code. Décisions du propriétaire citées dans l'additif de
`docs/adr/0009-remplacant-hermeto-go.md` du même jour. Référence : Hermeto 0.64.0, `yarn/main.py`.

## Mesures préalables (15:50Z à 15:57Z, fermeture du rejeu `4347e7c1`, Traefik `webui`, yarn 4.18.0)

- **Somme de `yarn.lock`** : c'est le sha512 du zip du cache. 619 sommes, 619 zips égaux, donc l'outil peut recontrôler
  seul chaque zip.
- **Zips sans somme dans le verrou** : 3 sur 622, des paquets de plateforme (`@rolldown/binding-linux-x64-gnu`,
  `@unrs-resolver/binding-linux-x64-gnu`, `lightningcss-linux-x64-gnu`). yarn 4 n'écrit pas de somme pour les paquets
  conditionnels ; leur seule preuve reste l'empreinte de l'archive vérifiée par `fetch`.
- **Entrées du verrou sans somme** : 47, soit 34 bindings et 11 lightningcss (tous conditionnels), 1 `patch:` et
  1 `workspace:`.

## Conception

1. **Portes**, toutes avant la première exécution de yarn (même `yarn --version`) :
   - `yarn.lock` : seulement `npm:`, `workspace:`, et `patch:` sur `npm:` ;
   - `.yarnrc.yml` : liste blanche de clés, sinon refus ;
   - `packageManager` exigé, en `yarn@4.x` ;
   - pas d'option `workspaces`.
2. **Exécution** sur une copie jetable des sources :
   - `.yarnrc.yml` réécrit depuis la liste blanche, plus les réglages de l'outil ;
   - environnement vidé et `HOME` neuf ;
   - registre en boucle locale (port éphémère) qui ne sert que les fichiers recontrôlés ;
   - `yarn install --immutable --mode skip-build`, avec `enableScripts: false`, `enableConstraintsChecks: false` et
     `checksumBehavior: throw`.
3. **Recontrôle** : chaque zip de `deps/yarn/cache` contre `yarn.lock`. Un zip sans somme doit être un paquet
   conditionnel ; tout zip en trop ou au sha512 faux fait refuser.
4. **Construction** : les quatre variables de Hermeto (`YARN_GLOBAL_FOLDER=${output_dir}/deps/yarn`,
   `YARN_ENABLE_MIRROR=true`, `YARN_ENABLE_GLOBAL_CACHE=false`, `YARN_ENABLE_IMMUTABLE_CACHE=false`), sans registre.

## Prédictions

| N° | Prédiction |
|---|---|
| Y1 | Traefik `webui` : prefetch code 0 par konflux-build-cli ; `yarn install --immutable` hors réseau avec les quatre variables seules, sortie déplacée, construit |
| Y2 | Somme du verrou contredite au prefetch : yarn refuse, aucun `bom.json` |
| Y3 | Zip du miroir changé après `generate-env` : yarn refuse à la construction (sinon l'état 1 n'a pas de témoin) |
| Y4 | Canaris : `postinstall` d'une dépendance, script de la racine, `yarn.config.cjs`, greffon, `yarnPath`, `exec:` ; chacun refusé avant yarn ou sans fichier canari, et chacun déclenché quand sa protection est coupée |
| Y5 | Sous `unshare -rn` au banc, l'étape va au bout : yarn n'a besoin de rien hors boucle locale (ce qui ne prouve pas qu'il en est empêché) |
| Y6 | Pièce R inchangée au rejeu entier |

Limites annoncées : l'image de la tâche devra porter node et corepack (et la version de yarn épinglée) ; le cache est celui
de l'architecture du prefetch ; yarn 2 et 3 sont refusés (non mesurés).
