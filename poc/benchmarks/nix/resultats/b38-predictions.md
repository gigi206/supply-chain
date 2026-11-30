# Jalon B38 : l'image de traefik dans Zot par digest, et le pod dans un espace neuf (prédictions)

Écrites le 30/11/2026 (UTC), avant toute construction et toute écriture. Choix du propriétaire, sur la lecture [b38-lecture-pod.md](b38-lecture-pod.md) : « A : espace neuf », hors de `livraison`. L'admission ne vérifie donc aucune signature : la provenance est vérifiée sur l'hôte (étape `verifier`).

## Ce qui change

- **Attribut neuf `imageOci` dans [b34/flake.nix](../b34/flake.nix) :**
  - il convertit `imageFinale` (archive Docker) en disposition OCI, par [b38-oci.py](../b38-oci.py) ;
  - les couches sont recompressées par gzip (niveau 9, mtime 0) et la configuration est gardée à l'octet ;
  - le digest du manifeste devient ainsi une sortie de Nix, et non le fruit de l'outil qui pousse ;
  - les 5 dérivations de B36 sont inchangées : `drvPath` évalués au commit `723e617d` et sur l'arbre modifié, égaux (23:01:16Z à 23:01:35Z) ;
  - à sec : 1 dérivation à construire (`traefik-oci-3.7.16-complet`), 45 chemins substitués depuis le cache.
- **[b17-provenance.py](../b17-provenance.py) :** une sortie en disposition OCI ajoute un sujet par manifeste, de nom `<sortie>/blobs/sha256/<digest>` et de sha256 égal au digest. Le sujet NAR du dossier reste.
- **[b35-publier.sh](../b35-publier.sh), S8 :** pour une sortie OCI, le fichier vérifié par `b16-attester.py` est le blob du manifeste.
- **[b38-zot-pod.sh](../b38-zot-pod.sh), neuf :** étapes `banc`, `pousser`, `verifier`, `pod`, `loki` et `retour`.
- **Le digest à pousser (`M`) sera pris dans le journal de `b17.sh`.** Le python de l'hôte donne `sha256:aaebc3ab…` deux fois. Celui de Nix peut en différer (zlib) : ce n'est pas prédit. Le digest `830956e3…` de la lecture était celui de crane sur l'archive décompressée : il ne sera pas poussé.

## Ordre et noms

1. **Commit** des outils et des prédictions.
2. **Construction :** `b17.sh` avec `NOM=b38`, `DOSSIER=b34`, `CIBLES_B17=imageOci`, en unité systemd. Store neuf `nix-b38`, provenance `resultats/b38-provenance.enonce.json`. Puis `nix build --rebuild` de `imageOci` dans ce store.
3. **Banc de publication :** `b35-banc.sh` avec `ATTRS_PUBLIES=imageOci`, `RSRC=~/.cache/supply-chain-poc/nix-b38/racine`, `PROV` égal à cette provenance et `SUJET_PROV=imageOci`.
4. **Banc de Zot :** `b38-zot-pod.sh banc`, avec un Zot 2.1.22 jetable (même binaire que sc-stockage, `33b9b5bf…`).
5. **Publication réelle :** `b35-publier.sh` avec `NOM=b38-pub`, et non `b38` : son dossier `nix-$NOM` est effacé au départ et ne doit pas être le store source.
6. **Poussée réelle :** `pousser`, puis `verifier`. Seulement si 2 à 5 n'ont donné aucun KO.
7. **Pod :** `pod`, puis `loki`. Le nœud reste à choisir (voir plus bas).

Les journaux du banc sont commités avant la publication réelle, car `b35-publier.sh` exige un arbre propre.

## Ce qui sera irréversible

- **Dans Zot :** le dépôt `nix/traefik`, avec le manifeste `@M` et ses 7 blobs (environ 50 Mo), sans étiquette. Il est hors de `builds/`, donc invisible de l'horodatage, du scan et des KPI. Il est poussé par `poc-ecriture`, et aucun compte ne peut le supprimer.
- **Dans `cache-openbao` :** les narinfo neufs et l'attestation `attestations/<imageOci>.provenance.dsse.json`.

## Choix pris par défaut (non choisis par le propriétaire)

- **Espace :** `essais-nix`, en Pod Security `restricted`.
- **Pod :**
  - nom `traefik-nix` ;
  - `automountServiceAccountToken: false` ;
  - racine en lecture seule, toutes les capacités retirées ;
  - limites de 500m de CPU et de 256 Mi de mémoire.
- **Arguments de traefik,** comme au test podman de B33 :
  - `web` sur :8000, avec `/ping` ;
  - le tableau de bord sur :8002 par `--api.insecure=true`, sans Service, joignable seulement par le proxy de l'API.
- **À la fin, le pod reste en service.** `b38-zot-pod.sh retour` le retire avec l'espace.

## Le nœud du pod : question ouverte

- **Pas `sc-stockage`.** Sur ce nœud, `sc-stockage.poc.test` se résout en `127.0.1.1` dans `/etc/hosts`, et Zot n'écoute que sur `192.168.161.13:5000`. curl y donne le code 000. Un pod là ne tirerait pas son image.
- **`sc-confiance`** résout vers `192.168.161.13`. Il porte OpenBao, la TSA et Chains, et 50 % de son CPU est déjà demandé.
- **`sc-build`** demande de tolérer le taint `zone=build:NoSchedule`.
- Le choix est demandé au propriétaire avant l'étape `pod`.

## Prédictions

| N° | Prédiction |
|---|---|
| P1 | `b17.sh` : 1 dérivation construite, le reste substitué ; `imageOci` absent du cache (chemin nouveau). Provenance : 2 sujets pour `imageOci`, le dossier (`nixNarSha256`) et le manifeste (`sha256` = `M`, « égal au fichier » en E6) ; FOD de la fermeture égales aux sources listées |
| P2 | `nix build --rebuild` de `imageOci` : identique (même NarHash, même `M`) |
| P3 | Banc de publication : 0 KO. Entre 1 et 4 narinfo neufs (au moins la sortie `imageOci` ; la source `b38-oci.py` si elle n'est pas déjà dans le cache). S8 : signature DSSE vérifiée, « sujet … présent dans l'énoncé » pour le blob du manifeste. Cache réel inchangé (3 596 narinfo, 3 attestations) |
| P4 | Banc de Zot : poussée par digest acceptée ; manifeste relu de sha256 `M`, octets identiques au blob de Nix ; `crane validate` réussit ; aucune étiquette ; poussée sous un digest altéré refusée |
| P5 | Publication réelle : 0 KO, existants inchangés, `verify --all` code 0, 0 non fiable ; Loki voit `token-nix-b38-pub-cache` et `token-nix-b38-pub-attestation` |
| P6 | Poussée réelle : HEAD anonyme 404 avant, 200 après ; catalogue de 159 à 160 dépôts ; manifeste relu identique ; `crane validate` réussit ; aucune étiquette ; le mot de passe n'apparaît pas dans le journal |
| P7 | `verifier` : signature de `supply-chain-attestation-1` vérifiée sur l'enveloppe de `imageOci`, avec le digest du manifeste relu dans Zot parmi les sujets. L'archive `95qpcgni…-traefik.tar.gz` est une dépendance résolue de B38, de même NarHash que son narinfo et que le sujet image signé de B37. L'enveloppe de B37 est vérifiée à nouveau |
| P8 | Pod : dry-run serveur accepté, prêt en moins de 180 s, `imageID` = `sc-stockage.poc.test:5000/nix/traefik@M`, 0 redémarrage. Par le proxy de l'API : `/ping` « OK », `/api/version` 3.7.16, `/dashboard/` servi, fichiers JS identiques à `webuiFinale`. Journal : 0 ERR. Témoins en dry-run : image par étiquette refusée (« par digest »), pod sans limites refusé |
| P9 | Loki voit les journaux du pod (`source="pods"`, `espace="essais-nix"`), l'audit de Zot sur `nix/traefik` et l'audit de Kubernetes sur `essais-nix`. Si une de ces sources manque, c'est un constat, pas une correction |

## Additif du 30/11/2026, 23:16:47Z, avant l'étape `pod`

Écrit après la construction, les bancs, la publication, la poussée et `verifier`, tous sans KO. Ces étapes seront comparées aux prédictions dans les résultats.

- **Témoins d'admission retirés de P8.**
  - Raison : chaque refus de Kyverno, même en dry-run serveur, compte dans l'alerte critique `KyvernoRefusAnormaux` (A5) de la brique 19, et ces témoins testeraient la brique 08, pas Nix.
  - L'étape `pod` ne fait qu'un dry-run, celui du pod réel. S'il est refusé, on s'arrête et on lit, sans nouvel essai.
- **Mesure refaite de la joignabilité de Zot depuis les nœuds :**
  - le code 000 noté plus haut venait de la CA illisible pour l'utilisateur `poc` : curl sortait en 77 ;
  - refaite avec `sudo -n curl`, la mesure donne : sc-stockage, code 7, connexion refusée (résolution en 127.0.1.1) ; sc-build et sc-confiance, HTTP 200 depuis `192.168.161.13` ;
  - containerd lui-même n'a été essayé sur aucun nœud.
- **P5 :** l'étape `loki` lit aussi les `sign/attestation` d'OpenBao par identité. Le journal de la publication ne montre que `token-nix-b38-pub-cache` (S12).
- **Occupation des nœuds** (pods en cours, par espace) :
  - sc-confiance : `kube-system` 10, `tekton-pipelines` 6, `kyverno` 4, et un pod chacun pour `openbao`, `tsa`, `tekton-chains`, `declencheurs`, `tekton-pipelines-resolvers` et `local-path-storage` ;
  - sc-build : un pod de `kube-system`, et les pods terminés de `builds`.
- **Sans politique réseau,** l'espace `essais-nix` a ses sorties ouvertes, à la différence des espaces de la plateforme. C'est une limite, non corrigée sans demande.
