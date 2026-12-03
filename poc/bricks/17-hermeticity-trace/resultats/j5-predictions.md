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
