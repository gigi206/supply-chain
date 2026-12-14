# Brique 16, Ubuntu 24.04, jalon T : comment les paquets noble entrent-ils dans le cluster ?

Préparée à sec le 14/12/2026, après la sonde H ([prédictions de T](u24-t-predictions.md), [journal](u24-t-sonde.log)). **Aucune requête de plus** : l'accord de la sonde couvrait deux GET en HTTP, sans reprise.

## Ce que la sonde a établi

`http://snapshot.ubuntu.com/…/dists/noble/InRelease` répond **301 vers `https://`**. `snapshot.ubuntu.com` ne sert pas en HTTP.

**Toute voie qui télécharge dans le cluster exige donc le port 443.** La politique `prefetch-deb-sortie` en service n'ouvre que le 80 (lue le 07/12). Changer d'image seule ne règle rien : la question porte sur un changement de politique ou sur un téléchargement hors du cluster.

## Lectures faites pour cette question (locales)

- **apt sans magasin de certificats** : le binaire `usr/lib/apt/methods/http` de l'image, lu sans exécution, contient les chaînes `Verify-Peer`, `CaInfo` et « No system certificates available. Try installing ca-certificates. ». Ce n'est **qu'un indice** : on ne sait pas, à la lecture, si `Verify-Peer=false` suffit à télécharger sans aucun certificat. Seule une sonde le dirait.
- **`ca-certificates`** n'est dans aucune des trois listes. Il dépend d'`openssl`, absent aussi. Sa version de `noble-security` est `20261130ubuntu0.24.04.1` (131 432 octets, sha256 `6feae112…`, index du cache). Le pod `prefetch-deb` est non root et sans capacité : il ne peut rien installer. Il faudrait des certificats montés (objet neuf) ou une image dérivée.
- **Sélecteur de la politique** : `tekton.dev/task: prefetch-deb`. Les noms des tâches sont gardés, donc **ouvrir 443 vaudrait aussi pour les pods trixie (06, 07d) et bookworm**.
- **P est touché de la même façon** : la fermeture du deb (jalon P) passe aussi par `prefetch-deb`.
- **ADR 0002** : sa décision 1 garde l'instantané rpm comme « archive de l'utilisé » dans Zot. Son point 5 dit que « le deb est hors de cette décision : il reste sur `snapshot.debian.org` ». Ubuntu n'y est pas couvert (« Rocky 9.7 seulement »), et le dessin prévoit un additif « sources d'Ubuntu » avant Q.
- **Précédents d'entrées venues de l'hôte** : Go (07d), Node (N4) et l'image (I) sont vérifiés sur l'hôte, publiés par digest dans Zot sous `entrees/` ou `amont/`, puis tirés par `preparer-builder` et inscrits par Chains dans la provenance (`*_ARTIFACT_INPUTS`).
- **Précédents de 443** : `prefetch-rpm` (05) et `prefetch-gomod` (03) sortent en 443 vers les adresses publiques, par décision du propriétaire.
- **Caches déjà vérifiés** : les 132 `.deb` du chroot (cache de BE1) et les 21 de l'amorce (cache de L1) sont là, au sha256 des listes. Sur les 205 chemins de l'union, **58 ne sont dans aucun cache** (racine seule).

**Écarté en une ligne** : `archive.ubuntu.com` sert en HTTP, mais ce n'est pas un instantané. RV ne pourrait pas tenir.

## Voies

| Voie (libellé) | Ce qui change pour T | Ce qui change pour P | Prix |
|---|---|---|---|
| **« Hôte puis Zot »** | Un script de l'hôte assemble l'arbre `miroir/` (deux `InRelease`, quatre `Packages.xz` et leurs copies by-hash, 205 `.deb`). Il prend les 147 `.deb` déjà vérifiés dans les caches et télécharge le reste en HTTPS depuis `snapshot.ubuntu.com` : 58 `.deb` et les index. Tout est vérifié par la chaîne des sommes. L'arbre est publié dans Zot comme un seul artefact, sous `entrees/builders/miroir-noble@sha256:…`, en tar déterministe dont le digest est calculable à sec. La variante de `preparer-builder` le tire et l'extrait avec Go et Node. **T n'a plus de copie de `prefetch-deb`** : deux tâches au lieu de trois | La fermeture se fait de même, sur l'hôte, puis dans Zot | Aucun changement de politique. Plus de dépendance aux 5xx de `snapshot.ubuntu.com` pendant les builds. Le téléchargement **sort de la tâche signée** : la provenance cite le digest Zot, comme pour Go et Node, et non l'URL de l'instantané. Écriture dans Zot (environ 140 Mo) et requêtes HTTPS, sous accord nommé. Plus de travail avant le seuil du 18/12 (script neuf, publication) |
| « 443 sans vérif TLS » | La copie de `prefetch-deb` passe `-o Acquire::https::Verify-Peer=false` (et `Verify-Host`) à `apt-helper`. L'intégrité vient toujours des sommes épinglées, comme pour le HTTP admis avec Debian. C'est le plus petit diff, et la provenance de la tâche est gardée | Même tâche, rien de plus | **Deux accords** : une sonde nommée maintenant (l'`apt-helper` de l'image, depuis l'hôte, en HTTPS, sur les deux fichiers de H ; réseau et `resolv.conf` dans la racine extraite), puis le **changement de politique** (443 en plus du 80, pour tous les pods `prefetch-deb`). TLS est présent mais non vérifié : seuls la confidentialité et la disponibilité sont en jeu, pas l'intégrité. Cela reste un signal à justifier dans un audit |
| « 443 avec certificats » | Même copie, avec `Acquire::https::CaInfo` vers un lot de certificats monté par un ConfigMap neuf de `builds`, bâti sur l'hôte depuis `ca-certificates` de `noble-security`, au `.deb` vérifié | Même tâche, même ConfigMap | La plus lourde : changement de politique, objet neuf dans le cluster, téléchargement du `.deb` de `ca-certificates`, un lot de certificats à tenir à jour. TLS vérifié |
| « Pas maintenant » | T reste à l'état de prédictions | — | La cible Ubuntu attend, et le seuil des 2× approche |

## Recommandation

**« Hôte puis Zot »**. Raisons, dans l'ordre :
1. Elle ne touche à aucune politique du cluster, alors que 443 s'ouvrirait aussi pour les pods trixie et bookworm, qui n'en ont pas besoin.
2. Elle suit deux précédents : Go, Node et l'image entrent déjà ainsi, et l'ADR 0002 garde l'instantané rpm dans Zot, en « archive de l'utilisé ». Ubuntu y entrera par l'additif prévu avant Q.
3. Elle retire la dépendance aux 5xx de `snapshot.ubuntu.com` (502 et 500 au relevé) pendant T, B et P.
4. Elle réutilise 147 `.deb` déjà vérifiés.

**Ce qu'elle coûte** : le téléchargement sort de la tâche signée. La provenance de T et de P citera un digest Zot, pas l'instantané. C'est le même compromis que pour Go et Node, mais il porte cette fois sur les paquets de distribution, ce qui n'a pas été fait pour Debian. Elle demande aussi plus de travail avant le seuil.

## Ce que lance la réponse

La réponse ne vaut que la **préparation à sec** de la voie choisie :
- prédictions retouchées en additif ;
- script écrit, commité et relu ;
- question nommée pour chaque sortie : requêtes, écriture dans Zot ou politique.

Rien n'est téléchargé, rien n'est écrit dans Zot, aucune politique n'est changée sur cette seule réponse. **T-0** (forme de l'arbre, hors ligne) reste valable quelle que soit la voie ; il se joue après la réponse.

## Budget

À 2026-12-14T16:22Z environ, la borne calendaire de la 16 vaut 234,4 h pour 160 h estimées. Le seuil des 2× (320 h) tombe vers le **2026-12-18 à 06:00Z**. Ce redessin l'entame. Restent T, B, L2, P, D, Q, S et RV : **la décision des 2× arrivera avant la fin de la cible Ubuntu.**

## Relectures

- Cadrage de la question relu par le conseiller avant l'écriture (après `b2ff1f3f`).
- Texte et recommandation : relecture à faire avant que la question soit posée.
