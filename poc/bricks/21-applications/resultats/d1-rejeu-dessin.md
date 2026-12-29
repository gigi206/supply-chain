# Étape D, rejeu de caddy : dessin et prédictions (à sec)

Écrit le 2026-12-29T23:00:11Z, avant le code. Rien n'est lancé dans une VM, rien n'est signé, Zot n'est pas lu.

## Dessin

Le domaine de rejeu de la brique 10 sert tel quel : même VM, mêmes clés, mêmes étapes. Trois morceaux changent.

1. **Outils joués dans la VM** : copies de ceux de la 10, dans `rejeu-caddy/`, produites par un générateur à remplacements explicites, comme pour les debs de la 16. Ceux de la 10 ne bougent pas : leurs empreintes sont dans la VSA de `sample-app`.
   - `web-dist` retiré ; dépôt `caddy.git` ; binaire `/caddy`.
   - **Version** : lue dans le TaskRun signé de `construire`, jamais dans le transport, puis passée à BuildKit. Refus si elle est absente, mal formée, ou si son tag n'est pas sur le commit déclaré.
   - **Second moteur** : `go build` dans un `chroot` aux chemins de la recette (`/src`, `/deps`, `/tmp/mod`, `/usr/local/go`). Hors du verdict, comme dans la 10.
   - Ligne `preparer-entrees` de `web-dist` remplacée par celle qui contrôle la version.
2. **Script de l'hôte** : `replay.sh` de la 10 accepte le nom de l'application, son dossier d'outils et sa politique par l'environnement. Valeurs par défaut inchangées.
3. **Politique** : `rejeu-caddy/politique-replay-caddy.md`, en projet. Le propriétaire la valide, puis une poussée la fige, avant la signature de la VSA.

**Délai de 24 h** : le build s'est terminé à 2026-12-29T22:45:02Z. Le seuil validé cite cette règle ; le propriétaire l'a levée pour le deb noble. La politique la garde ; la lever est son choix.

## Banc de l'hôte

`rebuild.sh` de caddy, joué sur l'hôte sans réseau, avec les outils du domaine : BuildKit 0.25.2, Go officiel de go.dev (archive vérifiée de la 10), busybox. Entrées de l'étape C.

**Écarts avec la VM** : BuildKit sans root, busybox de l'hôte et non celui de Debian, mémoire et disque de l'hôte, chemins du script réécrits, bundles horodatés remplacés par la provenance déjà vérifiée à l'étape C.

| N° | Attendu | Confiance |
|---|---|---|
| D1-1 | Le générateur refuse une règle qui ne sert pas ; aucun `sample-app` ni `web-dist` restant hors commentaires | haute |
| D1-2 | Version lue dans la provenance signée : `v2.11.9` ; refus sans version, mal formée, ou tag d'un autre commit | haute |
| D1-3 | Image reconstruite avec le Go officiel : `df740531` | moyenne : vrai pour `sample-app`, mais caddy inscrit des chemins (pas de `-trimpath`) |
| D1-4 | Second moteur : binaire `dbc6eaec` | moyenne, même raison |
| D1-5 | Témoin négatif : un octet changé dans une source donne une autre image, verdict FAILED | haute |
| D1-6 | Racine de BuildKit au plus 6 000 Mo ; la VM avait 9 497 Mo libres le 28/12 | moyenne |
| D1-7 | `replay.sh` sans variable nouvelle : mêmes valeurs qu'avant | haute |

**Si D1-3 échoue** : comparer les binaires, trouver le chemin ou l'option en cause, puis décider avec le propriétaire, car la recette signée pourrait devoir changer.

## Corrections après relecture par le conseiller (2026-12-29T23:05:32Z, avant tout lancement)

- **`replay.sh` de la 10 n'est pas modifié** : le script de l'hôte sera une copie propre à caddy, comme pour les debs de la 16. D1-7 devient : aucun fichier de la 10 modifié.
- **Le commit est celui d'un tag**, pas la tête de `main` : le bundle git porte toutes les références, et l'outil exige que le tag de la version désigne le commit déclaré.
- **Dossiers propres à caddy dans la VM** : `~/caddyrv` et `/var/lib/caddyrv-buildkit`. Ceux de `sample-app` ne sont pas touchés.
- **D1-3 doit pouvoir échouer** : le banc utilise l'archive de Go du domaine, à l'empreinte inscrite dans `replay.sh`, et vérifie que son image de build n'est pas celle de la plateforme.
- **Mémoire** : plafond de 5600 Mo, pour une VM de 6 Gio. **Place** : tout ce qui est écrit est compté, pas seulement BuildKit. Les 9 497 Mo libres de la VM sont à relire.
- **Limite** : le banc simule cosign. Les bundles horodatés ne seront vérifiés que dans la VM.
- **Lu dans le dépôt** : `workspace/caddy` se lit en anonyme ; `poc-replay` peut écrire dans `builds/vsa/caddy` par digest ; l'étape de la porte de la 10 ne sert que `sample-app`, elle est à écrire pour caddy.
