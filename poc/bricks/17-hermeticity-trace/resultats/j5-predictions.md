# Brique 17, J5 : nom de l'image, vérification et montages de Tetragon (prédictions écrites avant la question)

Écrites le 03/12/2026, après le choix « Archive sur sc-build (Recommandé) » (23:50:02Z), avant toute requête. Commitées avant la question.

## Ce que J5 lit

Relevé à distance, en lecture seule, de `cilium/tetragon` à l'étiquette `v1.8.0` (épinglée), par `gh api` vers `api.github.com`. `gh` sert les identifiants enregistrés du propriétaire, sans `GITHUB_TOKEN` dans l'environnement : les requêtes partent sous son compte GitHub. Rien n'est téléchargé (ni image, ni chart, ni SBOM) ni vérifié. Adresses électroniques masquées à l'écriture ; réponses brutes sous `~/.cache` (hors git), effacées après.

1. **`verify`** : `docs/content/en/docs/installation/verify.md` en entier, avec ses numéros de ligne.
2. **`chart`** : le chemin du chart dans l'arbre, ses `values.yaml` (lignes qui citent l'image, le registre, l'étiquette, un digest, `hostNetwork`, `hostPID`, `privileged`, BTF, bpf ou procfs) et la liste de ses gabarits, avec leurs lignes `hostPath`, `hostNetwork`, `hostPID`, `privileged`, `mountPath` et les arguments de l'agent.
3. **`options`** : lignes des pages de `docs/` qui citent `procfs`, `btf`, `/sys/fs/bpf`, `bpffs`, `hostPID` ou `host-pid`.

Ce que J5 ne fait pas : ni téléchargement, ni vérification par cosign, ni ssh, ni pod. Le téléchargement et la vérification feront l'objet d'une question à part, avec le nom, la source et la taille de ce qui sera téléchargé.

## Prédictions

| N° | Prédiction | Sur quoi elle repose |
|---|---|---|
| P1 | `verify.md` nomme l'image sous `quay.io/cilium/tetragon`, par une étiquette et non par un digest | Habitude des projets de Cilium ; non lu |
| P2 | La vérification de l'image est sans clé : `--certificate-github-workflow-repository cilium/tetragon` et `--certificate-oidc-issuer https://token.actions.githubusercontent.com`, comme pour le SBOM (ligne 63 lue par J3) | J3, ligne 63 de `verify.md` (coupée à 200 caractères) |
| P3 | Le chart est sous `install/kubernetes/tetragon` ; son `values.yaml` donne `quay.io/cilium/tetragon` comme dépôt de l'image, sans digest épinglé par défaut | Non lu |
| P4 | Les gabarits montent des chemins de l'hôte par `hostPath` (au moins bpffs `/sys/fs/bpf` et le `/proc` de l'hôte), et le conteneur de l'agent est `privileged` | Mémoire du conseiller ; non lu |
| P5 | Le chart met `hostNetwork: true` par défaut | Mémoire du conseiller ; non lu |
| P6 | Le chart ne met pas `hostPID` : il lit le `/proc` de l'hôte par un montage | Non lu |
| P7 | L'agent a une option qui désigne le chemin de procfs (`--procfs` ou équivalent) | Non lu |
| P8 | Aucune ligne lue ne dit comment Tetragon relie un événement à un conteneur voisin sans l'espace PID racine | J1 : la documentation ne cite ni Kata ni gVisor |

## Additif avant la question (relecture du conseiller, après le commit `38ea4c2b`)

- **Étape ajoutée, `manifeste`** : la question du téléchargement devra annoncer le nom, la source et la taille de l'image, et GitHub ne donne ni l'une ni l'autre. Si `verify.md` et `values.yaml` nomment bien `quay.io/cilium/tetragon` (P1 et P3), J5 lit **le seul manifeste** de l'image à l'étiquette nommée, en anonyme, avec une configuration de registre vide (`crane` 0.20.6, épinglé dans `mise.toml`) : digest de l'index, digest de la variante amd64, somme des tailles de ses couches. Aucune couche n'est tirée. Si le registre lu diffère de P1, l'étape s'arrête sans requête. Second hôte joint : `quay.io`.
- **`verify.md`** : J5 archive les titres et les blocs de commande avec leurs numéros de ligne, entiers, sans coupe à 200 caractères (c'est elle qui avait tronqué la ligne 63 à J3), et pas la prose. La page brute reste dans le cache, effacé après.
- **Étape `options` élargie** : elle cherche aussi si l'agent démarre sans l'API de Kubernetes (`k8s-api`, `kubeconfig`, `cri`) et s'il monte lui-même bpffs, tracefs ou cgroup (`mount`). Elle écrit où elle a cherché. Si aucune ligne n'est trouvée dans les `.md`, elle se rabat sur les fichiers de l'arbre dont le nom contient « flags » : zéro ligne dans les `.md` seuls ne prouverait rien.
- **Noms de tiers** : de `Chart.yaml`, J5 n'extrait que `version` et `appVersion` (le fichier liste d'ordinaire ses mainteneurs).

| N° | Prédiction ajoutée | Sur quoi elle repose |
|---|---|---|
| P9 | L'image est publiée en index multi-architecture, avec une variante amd64 ; ses couches font entre 50 et 300 Mo compressées | Taille habituelle d'un agent eBPF en Go ; non lu |
| P10 | L'agent a une option pour démarrer sans l'API de Kubernetes | Non lu |

*Ce qui en dépend* : P4 à P7 disent quelle forme du pod d'essai reste sans aucun champ `host*`, la seule admissible en service (voir la préparation de l'étape Tetragon dans le README). Si l'agent ne peut pas tourner sans ces montages, l'essai mesurera aussi ce manque.

## Résultats (« Lance J5 (Recommandé) », 2026-12-03T23:57:29Z)

Passage de `verify`, `chart`, `options` et `manifeste` de 23:58:24Z à 23:59:22Z, code 0 ; second passage de `manifeste` seul de 00:00:11Z à 00:00:13Z le 04/12 ([chrono](chrono.tsv)). Journaux : [`j5-verify.log`](j5-verify.log), [`j5-chart.log`](j5-chart.log), [`j5-options.log`](j5-options.log) et son [complément](j5-options-complement.log), [`j5-manifeste-passage1.log`](j5-manifeste-passage1.log), [`j5-manifeste.log`](j5-manifeste.log).

| N° | Verdict | Ce qui est lu |
|---|---|---|
| P1 | **Non tenue sur `verify.md`, tenue sur le chart** | `verify.md` n'écrit pas le nom de l'image : `<Image URL>` (lignes 26, 54 et 63). Le chart nomme `quay.io/cilium/tetragon`, étiquette `v1.8.0`, sans digest (`values.yaml`, lignes 45 et 46) |
| P2 | **Non tenue** | L'image se vérifie par une identité exacte, pas par le dépôt du workflow : `--certificate-identity 'https://github.com/cilium/tetragon/.github/workflows/build-images-releases.yml@refs/tags/<release tag>'` et `--certificate-oidc-issuer https://token.actions.githubusercontent.com` (`verify.md`, lignes 23 à 26). Seul le SBOM se vérifie par `--certificate-github-workflow-repository cilium/tetragon` (ligne 63) |
| P3 | **Tenue** | Chart sous `install/kubernetes/tetragon`, `version` et `appVersion` 1.8.0 ; dépôt `quay.io/cilium/tetragon`, étiquette `v1.8.0`, aucun digest |
| P4 | **En partie** | Montages de l'hôte par `hostPath` : `/var/run/cilium`, `/var/run/tetragon`, le dossier d'export, `/sys/fs/bpf` et le `/proc` de l'hôte (monté sur `/procRoot`) (`daemonset.yaml`, lignes 85 à 105). **Mais l'agent n'est pas `privileged` par défaut** (`values.yaml`, ligne 57) : un commentaire cite une capacité qui permet de monter bpffs, tracefs et cgroup2 et de charger des programmes BPF (lignes 68 et 69 ; la capacité elle-même n'est pas dans les lignes retenues). Quand l'agent n'est pas privilégié, un conteneur d'initialisation privilégié monte bpffs sur l'hôte (`_container_mount_bpf_fs.tpl`, lignes 2 et 19) |
| P5 | **Tenue** | `hostNetwork: true` par défaut (`values.yaml`, ligne 39 ; `daemonset.yaml`, ligne 77) |
| P6 | **Tenue** | Aucune ligne `hostPID` dans le chart ; le `/proc` de l'hôte arrive par un montage |
| P7 | **Tenue** | `--procfs`, par défaut `/proc/`, « Location of procfs to consume existing PIDs » (`pkg/option/flags.go`, ligne 537, complément) ; `--btf` désigne un fichier BTF (ligne 534) |
| P8 | **Tenue, sur les lignes lues** | Aucune ligne retenue ne dit comment un événement est relié à un conteneur voisin sans l'espace PID racine |
| P9 | **Tenue** | Index OCI `sha256:5ed9088a1582131d71b06c98e0d549a37a71ae63ab13aabefc7a47553c822a9d`, variantes linux/amd64 et linux/arm64 ; amd64 `sha256:ecd2dc7dc31beccc54e40b7a3180f4a7c1f5feb27c901c26fb83af80bd38504f` (contrôle égal), 13 couches, **97 657 124 octets compressés** ; configuration `sha256:189763672677480d714c762aeb693e129d186597e7d84319c66615c1725ec297`. Le digest de l'index est calculé sur les octets rendus par `crane`, sans relecture de l'en-tête du registre |
| P10 | **En partie** | Les options `--enable-k8s-api`, `--k8s-kubeconfig-path`, `--enable-cri` et `--cri-endpoint` existent (`pkg/option/flags.go`, lignes 47, 48, 142 et 143). Leur valeur par défaut n'est pas dans les lignes retenues : que l'agent démarre sans l'API n'est pas lu |

**Écarts**
- La garde de `manifeste` exigeait que `verify.md` nomme `quay.io/cilium/tetragon` ; la page n'écrit que `<Image URL>`. L'étape s'est arrêtée sans requête. La garde a été remplacée par l'image exacte du bloc de l'agent dans `values.yaml`, commitée (`843947e1`) avant un second passage de cette seule étape. Le journal du premier passage est gardé sous un autre nom.
- L'affichage de `motif` a perdu le texte des lignes Go (elles commencent par une tabulation). Le complément est tiré du cache du passage, sans requête ; l'affichage est corrigé dans le script.

*Lecture de la session, non mesurée* : sans aucun champ `host*`, le pod d'essai n'a ni `/procRoot` ni bpffs de l'hôte. Dans l'invité, l'agent devrait lire le `/proc` de son propre conteneur et monter bpffs lui-même, ce que permet un conteneur privilégié sous Kata. Que cela suffise n'est pas lu.
