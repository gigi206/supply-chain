# Brique 16, Ubuntu 24.04 : lecture de sbuild 0.85.7 avant T

Préparée à sec le 2026-12-14, après BE1b ([voies et résultat](u24-voies-question.md)). Rien n'est téléchargé tant que la question ci-dessous n'a pas de réponse.

## Pourquoi

Le levier `--skip=output/dev` retenu (« Levier ./dev (Reco.) ») donne un chroot dont `./dev` est un dossier vide (BE1b). sbuild 0.89.3, celui de la VM, recrée lui-même ce qui manque sous `/dev` (lu). **sbuild 0.85.7, celui de T et de D dans la racine noble, n'est pas lu** : ni l'existence de `sbuild-usernsexec`, ni le paquet qui pose `/dev`, ni ce que fait son extraction. S'il suppose présentes des entrées que le levier retire, le levier casse D.

## Ce que la réponse « Télécharger (Reco.) » lance

- **Deux fichiers**, depuis `snapshot.ubuntu.com` seul, sommes et tailles lues dans [`racine-noble.txt`](../ubuntu2404/racine-noble.txt) :
  - `pool/main/s/sbuild/libsbuild-perl_0.85.7_all.deb`, 85 926 octets, sha256 `322274fa145ef1424f5cc8e41c41115cd7283534f9853d5a6dfa0d56e98a5050` ;
  - `pool/main/s/sbuild/sbuild_0.85.7_all.deb`, 86 884 octets, sha256 `8ce14905cb5d300b772ef082f3810b09426c151f521ce2f0694b94af62be0844`.
- URL : l'instantané de T, `https://snapshot.ubuntu.com/ubuntu/20261210T000000Z/` suivi du chemin. Règles de curl de BE1 : `curl -q`, HTTPS seul, sans `-L`, une redirection suivie au plus et vers le même hôte, arrêt sur 5xx, 000, taille ou somme fausses. **Reprises non comprises.**
- Dépôt : un dossier neuf et vide, `~/.cache/supply-chain-poc/16/u24-sb085/` ; extraction par `dpkg-deb -x` dans un sous-dossier ; **rien n'est exécuté**. Données de tiers, hors de git ; noms et adresses masqués dans tout extrait cité.
- Lecture du code (`Sbuild/ChrootUnshare.pm`, `sbuild-usernsexec` s'il existe, `Sbuild/Utility.pm`), écrite dans cette note, puis commitée.
- Pas de script : deux requêtes et une extraction, en commandes montrées ici. Ni cluster, ni Zot, ni VM, ni sudo, ni signature.

**Prix** : ces deux fichiers sont déjà dans la liste de la racine noble. Le banc de T les fera venir de toute façon, par `prefetch-deb`. La question ne fait qu'avancer la lecture, pour environ 170 Ko.

## Prédictions

| Repère | Prédiction | Confiance |
|---|---|---|
| S1 | Deux requêtes en 200 ; tailles et sha256 égaux à la liste ; hôte vu : `snapshot.ubuntu.com` seul | haute |
| S2 | En mode `unshare`, 0.85.7 ne peut pas compter sur les nœuds de type 3 et 4 du tar : dans un espace de noms sans privilège, `tar` ne peut pas les créer. Il les **crée ou les monte lui-même** | moyenne-haute (raisonnement, pas lecture) |
| S3 | Il crée aussi ce qui manque parmi les liens `fd`, `stdin`, `stdout`, `stderr`, `ptmx` et les dossiers `pts` et `shm` | moyenne : c'est le cas en 0.89.3 ; en 0.85.7, ces entrées pourraient venir du tar |
| S4 | Son extraction n'exige aucune entrée sous `./dev/` | moyenne |

**Lecture écrite d'avance** :
- S2 à S4 tenues : le levier est compatible avec sbuild 0.85.7 à la lecture ; la mesure reste au banc de D (BE2).
- S3 ou S4 échouée : le levier casse D en l'état. Il faudra soit un crochet qui recrée ces entrées sans en-têtes écrits à la main, soit le repli « comparaison qui écarte `./dev` ». Question à poser avant T.

## Choix

| Option (libellé) | Contenu | Prix |
|---|---|---|
| **« Télécharger (Reco.) »** | Les deux `.deb` ci-dessus, lecture du code avant T | Deux requêtes externes vers `snapshot.ubuntu.com`, environ 170 Ko |
| **« Lire au banc de T »** | Rien n'est téléchargé maintenant ; la lecture se fait quand T fait venir la racine | Un refus de 0.85.7 n'apparaîtrait qu'après l'écriture de la recette de T, voire au banc de D |

**Recommandation : « Télécharger (Reco.) »**. Le calendrier est la ressource rare : 233,6 h au 2026-12-14T15:35Z pour 160 h estimées, seuil des 2× (320 h) vers le 2026-12-18 à 06:00Z, alors que T, B, L2, P, D, Q, S et RV restent à faire. Lire maintenant évite de refaire la recette de T.

## Relectures

- Forme de la question vue par le conseiller avant écriture (après le commit `fb611dfd`) ; cette note elle-même n'est pas relue.
