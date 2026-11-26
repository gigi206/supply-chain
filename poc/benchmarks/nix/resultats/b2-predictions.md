# Jalon B2 à sec : bootstrap et cache signé, prédictions avant passage

Accord du propriétaire : « Oui, jalon à sec » (26/11/2026), après la réouverture de Nix pour les binaires statiques (Go) et les images distroless, en SLSA Build L3 (spec 1.2).

**À sec** : évaluation seulement (aucune construction de paquet), aucun cluster, aucune installation, aucun accès au cache public. Le seul nixpkgs utilisé est celui du verrou du banc B (`nixos-25.11.12484.b6018f87da91`, narHash `sha256-IWpaImuKa1YVOmnuPyyzbG6/Q6ZgKaOsP4sXmfTbkdQ=`), déjà présent dans le store. Le cache signé est un cache `file://` local, sur une clé de test générée pour le banc.

Ce que j'ai déjà lu avant d'écrire ces prédictions (cadrage du 26/11) :
- le stdenv part de l'archive binaire `bootstrap-tools` (Hydra, 10/02/2024) et d'un `busybox` binaire ;
- Go 1.24 et 1.25 sont compilés par le binaire go.dev 1.22.12, Go 1.26 par le binaire 1.24.13 ;
- `minimal-bootstrap` (stage0-posix 1.6.0 jusqu'à gcc 13.2.0) n'est pas référencé sous `pkgs/stdenv`.

Je n'ai compté aucune dérivation avant d'écrire ce fichier.

## Mesures et prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| M1 | Fermeture de build de `.#app` et de `.#image` : nombre de dérivations, dont dérivations à sortie fixée (sources, FOD) et dérivations à compiler | Entre 300 et 900 dérivations pour chacune ; les FOD font entre 30 et 50 % du total ; `.#image` ajoute moins de 30 % à `.#app` |
| M2 | Graines binaires de ces fermetures (FOD qui servent de `builder`, et FOD reconnues par leur nom : `bootstrap-tools`, `busybox`, archive go.dev) | Au moins 3 graines : `bootstrap-tools`, `busybox` et `go1.22.12.linux-amd64` ; la détection par `builder` peut en trouver d'autres, que je ne sais pas nommer à l'avance |
| M3 | Origine des sources (FOD) : clone git, archive d'un hébergeur git (GitHub, GitLab…), autre archive | Clone git : moins de 10 % des FOD ; la majorité sont des archives hors hébergeur git (ftp.gnu.org, miroirs) |
| M4 | Fermeture de `minimal-bootstrap.gcc-latest` : nombre de dérivations, graines, recouvrement avec M1 | Entre 40 et 150 dérivations ; une seule graine exécutable (`hex0-seed`) ; ni `bootstrap-tools` ni `busybox` ; **0 dérivation commune** avec la fermeture de `.#app` (confirme que le stdenv ne s'y raccorde pas) |
| M5 | Cache `file://` signé par une clé de test, sur une fermeture déjà présente dans le store (celle de Nix 2.34.9, faute de sorties de sample-app : elles ont été ramassées) | Copie signée vérifiée ; substitution dans un store vierge (`local?root=`) avec `require-sigs` et la seule clé de test : réussie |
| T1 | narinfo altéré (`NarHash` changé), signature d'origine conservée | Refusé (signature invalide) |
| T2 | NAR altéré (fichier compressé remplacé), narinfo intact | Refusé à la substitution (empreinte du NAR ou du fichier) |
| T3 | narinfo re-signé par une autre clé, non approuvée | Refusé (aucune signature approuvée) |
| T4 | NAR altéré **puis** narinfo recalculé et re-signé avec la clé de test (vol de clé simulé) | **Accepté** : la signature prouve le signataire, pas le build. C'est la limite à montrer |
| T5 | Même cache servi sans signature, `require-sigs` actif | Refusé |

## Ce que ce jalon ne mesure pas

- Aucune construction depuis le bootstrap : ni durée, ni reproductibilité des toolchains reconstruites.
- Aucun S3, aucun WORM (relevé documentaire seulement, cadrage du 26/11).
- Rien dans Tekton ni dans Kata (B-5 reste non mesuré).
- Le coût du raccordement du stdenv et de Go à `minimal-bootstrap` : M4 dit seulement si les deux fermetures se recouvrent.
