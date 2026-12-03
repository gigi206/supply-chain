# Brique 04 : build hermétique et reproductible (partie locale)

Seuil (README, brique 04) :
- 0 connexion sortante ;
- 2 builds donnent le même sha256 (binaire Go, image) ;
- une fermeture altérée fait refuser le build, pour chaque gestionnaire.

## Montage

- **BuildKit 0.25.2 en démon éphémère**, avec runc 1.3.3 (nixpkgs épinglé), en root dans la VM de développement, **sans Docker** : worker OCI, snapshotter `native`. Sur la plateforme, il y aura un démon par TaskRun (`buildctl-daemonless`).
- **Image de build construite par la plateforme** ([`Dockerfile.builder`](Dockerfile.builder)) :
  - toolchain Go 1.26.10 officielle, téléchargée comme module `golang.org/toolchain` et vérifiée par sum.golang.org ;
  - busybox 1.36.1 statique ;
  - aucune image de base externe (`FROM scratch`).

  C'est une version réduite de la brique 11.
- **Build de sample-app** ([`Dockerfile`](Dockerfile)) :
  - l'image de build est un **contexte nommé épinglé par digest** (`oci-layout://builder@sha256:…`) ;
  - la fermeture Hermeto est un contexte nommé monté en lecture seule et servie en `GOPROXY` ;
  - la compilation tourne avec `RUN --network=none` ;
  - l'image finale part de `scratch`, avec un utilisateur non root.
- Réglages de reproductibilité : `SOURCE_DATE_EPOCH=0`, sortie OCI avec `rewrite-timestamp=true`, `--no-cache` à chaque build.

## Résultats ([`bench.sh`](bench.sh), journal : [`resultats/bench.log`](resultats/bench.log))

| Test | Résultat |
|---|---|
| Image de build, 2 builds | **Identique** (`sha256:bdd56bab…`) |
| **Image sample-app, 2 builds sans cache depuis 2 chemins** | **Identique** (`sha256:3a7ca1b1…`). Mêmes digests à l'exécution suivante du banc, soit 4 builds identiques |
| Binaire extrait de l'image comparé au binaire de la brique 03 (même toolchain, compilé hors BuildKit sous `unshare -rn`) | **Identique** (`e3749c68…`) : le résultat ne dépend pas de l'environnement d'exécution |
| Négatif : build sans fermeture | **Refusé** : aucun module disponible, la fermeture est la seule source |
| Négatif : sortie réseau depuis une étape `--network=none` | **Refusée** (`wget: bad address`) |
| Fermeture altérée (zip Go, archive npm) | **Refusée** : banc B, [`reference/hermeto.sh`](../../benchmarks/nix/reference/hermeto.sh) ; blob altéré dans le registre : brique 03 |

Durée du banc : ≈ 2 min (4 builds sans cache, dont 2 de l'image de build).

## Rejeu sur le laptop (29/10/2026)

Journal : [`resultats/bench-laptop.log`](resultats/bench-laptop.log). Outils de [`mise.toml`](../../../mise.toml) ; BuildKit 0.25.2 et runc 1.3.3 du même nixpkgs que dans le cloud, mais démon **rootless** (rootlesskit 2.3.5, `--net=host`), sans root ni Docker.

| Mesure | Cloud (root) | Laptop (rootless) |
|---|---|---|
| **Image sample-app** | `sha256:3a7ca1b1…` | **identique**, 11 h 09 plus tard, sur un autre hôte (et sur deux passages complets) |
| Binaire dans l'image | `e3749c68…` | **identique** |
| Image de build, 2 builds | identique (`bdd56bab…`) | identique (`509f03bb…`), mais **différente du cloud** |
| Négatifs (sans fermeture, sortie réseau) | refusés | refusés |
| Durée | 113 s | 51 s |

Un second passage avec la **release amont** de BuildKit et de runc (au lieu du nixpkgs) donne les **mêmes digests** (`509f03bb…`, `3a7ca1b1…`). Le digest ne dépend donc ni du binaire BuildKit ni du mode root ou rootless : les couches de l'image de build ont toutes uid/gid 0 et des dates à 0, sans en-tête pax.

L'écart de l'image **de build** vient donc d'une **entrée** (busybox statique ou arbre de la toolchain Go), et on ne peut pas trancher : le cloud n'avait pas archivé ces entrées par digest. **Enseignement** : chaque entrée de l'image de build (archive de toolchain, binaires copiés) doit être archivée et inscrite par digest dans la provenance de cette image (brique 11). L'image de l'application, elle, ne dépend que du binaire et de BuildKit, d'où son identité.

## Constats

- **Le binaire ne dépend que des entrées** (toolchain, fermeture, sources, options) : même sha256 dans BuildKit et hors BuildKit. C'est ce que le replay indépendant (brique 10) exploitera : un autre domaine d'administration peut rebâtir avec un autre moteur et comparer.
- L'**image de build** doit être construite par la plateforme et épinglée par digest. Une image de base prise sur un registre public devient une entrée non maîtrisée.
- L'interface npm est construite hors ligne mais **hors de BuildKit**, avec le Node de l'hôte. Pour que Node vienne aussi d'une image archivée, l'image de build devra embarquer Node (2c, brique 11).
- Le démon tourne ici **en root, avec le réseau de l'hôte par défaut** ; le blocage réseau tient à `--network=none` par étape. Sur la plateforme, il faudra en plus une NetworkPolicy deny-all sur le pod de build et une isolation (rootless avec seccomp/AppArmor, ou Kata).

## Reste à faire sur le laptop

**Additif du 03/11/2026** : BuildKit en pod, la tâche de push séparée et la NetworkPolicy sans sortie sont faits en J7 de la 08 (voie A : root dans un pod Kata privilégié, le rootless étant mesuré impossible sous Kata). La suite est au [protocole du 03/11/2026 de la brique 03](../03-deps-closure/README.md), section « Suite sur le laptop ».

**Additif du 03/11/2026, 16:46 UTC (F1 de la brique 03, Traefik)** : pour yarn 4.18.0, **le seuil « fermeture altérée → build refusé » n'est pas atteint pour les paquets conditionnels** (natifs par plateforme), qui n'ont pas de checksum dans `yarn.lock`. Un zip natif linux-x64 altéré dans la fermeture est installé hors réseau sans erreur ([relevé](../03-deps-closure/resultats/f1-releve-complementaire.log)). Il est refusé pour les autres paquets yarn (`YN0018`) et pour gomod (« checksum mismatch »).

- BuildKit **en pod** (rootless, déjà validé hors pod sur le laptop, ou Kata) dans une tâche Tekton, avec push dans une tâche séparée ; sujets et `resolvedDependencies` de la provenance Chains (B-5, brique 08).
- ~~2 hôtes à ≥ 1 h d'écart~~ : fait (cloud, laptop) ; reste le replay indépendant (brique 10).
- Traefik : gomod + yarn berry, interface construite dans l'image de build.

## Clôture (01/12/2026, 2026-12-01T23:06:30Z)

Décision du propriétaire « Clore avec l'écart », verbatim, sur la question « Que fait-on de la 04, dont le seuil n'est pas atteint pour les paquets yarn conditionnels ? » (choix proposé : clore avec l'écart, ou garder ouverte). **La 04 est close avec un écart accepté (yarn conditionnels) et des réserves.**

- **Seuil** :
  - 0 connexion sortante : tenu, prouvé par des refus ; `--network=none` au banc (28 et 29/10, [`resultats/bench.log`](resultats/bench.log), [`resultats/bench-laptop.log`](resultats/bench-laptop.log)) ; test 6 rejoué sous RKE2 le 01/12 (2026-12-01T18:07:17Z, 0 KO : sorties de `construire-image` refusées `POLICY_DENIED`, adresse usurpée refusée `INVALID_SOURCE_IP`, [`preuves-test6.log`](../08-trust-plane/resultats/preuves-test6.log)) ; construction sans réseau conforme au rejeu du 01/12 ([`rejeu-go-amont-1.log`](../08-trust-plane/resultats/rejeu-go-amont-1.log), `buildkit.sh sans_reseau`) ;
  - 2 builds, même sha256 : tenu ; banc `3a7ca1b1` (Go 1.26.10 : 4 builds, 2 hôtes, root et rootless, deux BuildKit) ; plateforme le 01/12 `f5e6bcb0` (Go 1.26.11, BuildKit v0.34.1 sous Kata, deux constructions depuis deux chemins, [`rejeu-go-amont-1.log`](../08-trust-plane/resultats/rejeu-go-amont-1.log), `buildkit.sh sample_app`) ; replay indépendant de `f5e6bcb0` (R4 de la [brique 10](../10-independent-replay/README.md)) `PASSED` le 25/11 ;
  - fermeture altérée refusée : gomod (banc B ; F3 dans `construire-image` le 03/11, « checksum mismatch », [README de la 03](../03-deps-closure/README.md)) ; npm (T3 du banc B, au `npm ci` sur l'hôte, [`hermeto.sh`](../../benchmarks/nix/reference/hermeto.sh)) ; yarn (`YN0018`, F1 de la 03), **sauf les paquets conditionnels**.
- **Écart accepté** : seuil « fermeture altérée → build refusé » **non atteint** pour les paquets yarn conditionnels (binaires natifs sans checksum dans `yarn.lock`, zip altéré installé hors réseau sans erreur, [relevé](../03-deps-closure/resultats/f1-releve-complementaire.log)) ; limite résiduelle déjà consignée dans l'[ADR 0000](../../../docs/adr/0000-assembler-ou-adopter.md) (constat de la brique 03), aucune note ne change.
- **Depuis** : fermetures deb (N5 de la [06](../06-deb-sbuild/README.md)) et rpm (M5a de la [05](../05-rpm-mock/README.md)) altérées refusées ; BuildKit en pod, push séparé et NetworkPolicy sans sortie faits en J7 de la 08 ; image de build `8c11e856` citée par digest dans `resolvedDependencies` de la provenance de l'application ([07c](../07c-reconstruction-go/resultats/07c-carte.md)) ; les lignes « Reste à faire sur le laptop » ci-dessus sont périmées ([relecture de docs/03](../../../docs/03-validation-briques.md#relecture-des-restes-01122026)).
- **Réserves** :
  - npm et yarn : refus mesurés sur l'hôte seulement, pas dans une tâche ;
  - Traefik : aucune image construite dans BuildKit sur cette branche ; interface (Node) et `web/dist` construites hors de BuildKit ;
  - image de build `8c11e856` assemblée sur l'hôte (`voie-d.sh`), sans provenance propre ; l'écart cloud/laptop de l'ancienne image de build (`bdd56bab`, `509f03bb`) n'a jamais été expliqué ; la « brique 11 » n'a pas de dossier (*additif du 03/12/2026, 2026-12-03T13:19:31Z : elle en a un désormais, en [cadrage à sec](../11-builder-bootstrap/README.md), où ce renvoi est listé, non adopté ; additif du 2026-12-03T16:36:50Z : la 11 est close le 03/12 sans le traiter*) ;
  - BuildKit en root dans un pod Kata privilégié (voie A) : B-5 non rempli ; la lecture seule de D5 n'est pas une frontière face à un root privilégié ;
  - refus réseau absents de Grafana (J7 de la 19b, à définir) ;
  - `f5e6bcb0` non reconstruite depuis le rejeu du 01/12 : sa VSA du 25/11 a été re-posée ;
  - recoupements possibles avec l'évaluation des fermetures menée dans une autre session ([relecture de docs/03](../../../docs/03-validation-briques.md#recoupements-avec-dautres-sessions)).
- **Effort : relevé en partie** : durées de banc (113 s dans le cloud, 51 s sur le laptop) ; F1 à F3 (protocole commun aux briques 03 et 04) relevés dans la 03 ; temps de la partie locale et des préparations non relevé ; estimation 1,5 pw au README racine, décision à 3 pw : la règle des 2× ne peut pas être jugée.
