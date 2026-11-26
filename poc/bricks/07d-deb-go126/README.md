# Brique 07d : deb de sample-app compilé en Go 1.26 (trixie-backports)

## État (note de 2026-11-26T13:49:44Z)

**Ouverte le 2026-11-26** (choix du propriétaire « Deb en Go 1.26 », verbatim, sur la question « Quel chantier ensuite ? »). Ce choix ouvre le chantier. Il ne vaut accord nommé ni pour un téléchargement, ni
pour une signature, ni pour une écriture dans Zot, Forgejo ou le cluster. La brique 06 reste close ; un additif daté y
renvoie ici.

**Heures** : comptées depuis 2026-11-26T13:49:44Z, première heure lue de la brique. La lecture faite avant, depuis la réponse du
propriétaire, n'a pas d'heure et n'est pas comptée.

## Pourquoi

Le deb en service (`60f25f5c`, révision 1.0.0-2 de la 06) est compilé avec `golang-1.24-go` 1.24.4-1 de trixie. Le scan
y trouve `GO-2026-6859` sur `stdlib@1.24.4`, en classe C : aucun VEX n'est possible
([relevé de la 07c](../07c-reconstruction-go/resultats/deb-go-6859.log)). La 07c a repéré `golang-1.26-go`
1.26.11-1~bpo13+1 dans trixie-backports (lu, pas mesuré dans un index vérifié).

## Seuil

Un deb de sample-app compilé en Go 1.26.11 de trixie-backports, construit par la plateforme (sbuild sous Kata, hors
réseau, fermeture vérifiée contre le verrou), signé (Chains, OpenPGP de la 09), admis par la porte, scanné par le CronJob
`scan/scan-sample-app-deb` sans entrée `stdlib@1.24.4`.

## Contrainte qui décide du prix (lue dans le dépôt)

- `prefetch-deb` ([tâche](../06-deb-sbuild/builder/prefetch-deb.yaml)) prend chaque paquet par son chemin `pool/main/…`, à
  **un seul instantané** (`INSTANTANE`, aujourd'hui `20261105T000000Z`), avec le sha256 et la taille de la liste fixée par la
  pipeline signée. Elle ne lit que `dists/trixie/InRelease` et son `Packages.xz`.
- Le verrou ([`verrou-deb.txt`](../../packaging/verrou-deb.txt), 162 lignes) contient aussi les paquets de la racine
  (`base-files`, `bash`…). Les paquets de backports sont dans le même pool (`pool/main/g/golang-1.26/`, à vérifier).
- Trois voies, à départager par la mesure de l'étape 1 :
  - **(ii) un seul instantané récent**, si les 162 lignes du verrou y sont encore à l'identique : la tâche `prefetch-deb`
    reste intacte ; seules changent les entrées des pipelines (instantané, InRelease, liste) ;
  - **(i) deux instantanés** (trixie au 05/11, backports récent) : la tâche change, donc re-signature, nouveau bundle et
    `taches.yml` de la porte ;
  - **(iii) tout résoudre à nouveau** à l'instantané récent : verrou, racine de sbuild (S4a) et fermeture refaits.
  Le choix entre (i) et (iii) revient au propriétaire si (ii) est impossible.

## Carte (à sec, aucune étape lancée)

| Étape | Contenu | Écrit dans | Accord |
|---|---|---|---|
| 1 | Relevé des index à `20261126T000000Z` ([script](index-instantane.sh)) : clés de ftp-master, InRelease et `Packages.xz` de trixie et trixie-backports, verrou comparé | cache de l'hôte | **téléchargement** |
| 2 | Voie d'instantané | — | choix si (ii) impossible |
| 3 | `debian/` en correctif : `Build-Depends` sur Go 1.26 (selon l'index : `golang-go` de backports ou `golang-1.26-go` et `PATH`), `golang-1.26-src` dans `rules`, changelog 1.0.0-3 | dépôt (correctif) | — |
| 4 | Verrou dérivé d'un build en réseau (voie S1/S2 de la 06), `.buildinfo` | cluster (pod), cache | nommé |
| 5 | Artefact de packaging (S4c), fermeture (S4b), pipelines re-signées, build S4d sous Kata, porte | Zot, cluster | nommés (écritures, signatures) |
| 6 | Signature OpenPGP de la 09 | Zot | nommé |
| 7 | Cible du CronJob `scan-sample-app-deb`, scan | cluster | nommé |
| 8 | VEX du deb, s'il est lié au digest : nouveau VEX signé | Zot | nommé |
| 9 | 13a : licence de la stdlib relue sur le copyright de `golang-1.26-src` (traduction « Go » → `BSD-3-Clause` validée sur 1.24) | dépôt | relecture du propriétaire |
| 10 | Rejeu de la 10 sur le deb, VSA | Zot, domaine de rejeu | nommé (VSA) |

Témoin prévu, sans coût : le nouveau verrou avec l'ancien `rules` doit faire échouer le build (`dpkg-query` sur
`golang-1.24-src`, voulu par l'axe 1 de la 13a).

Le rejeu de la 10 impose 24 h d'écart : c'est un délai de calendrier, pas de l'effort.

## Estimation

**16 h, seuil de décision 32 h** (règle des 2×). Fondée sur la révision 1.0.0-2 de la 06, même opération sans changement
de fermeture : 71 commits entre 2026-11-13T14:04:42Z et 2026-11-16T22:02:09Z (calendaire) ; cœur S3 à S4d le 14/11 de
21:57:18Z à 23:11:01Z, S4d3 le 15/11 de 20:24:36Z à 20:39:34Z, S5 le 16/11 de 15:09:15Z à 15:40:27Z (heures lues dans
les messages de commit). S'y ajoutent ici : instantané et fermeture, scan, VEX, licence, rejeu. C'est une estimation,
pas une mesure.
