# Brique 17, J1 : prédictions (écrites avant tout passage, non lancé)

J1 n'est pas lancé. Il demande un accord nommé, parce qu'il sort vers deux hôtes : `api.securityscorecards.dev` et `api.github.com`. **`gh` sert les identifiants enregistrés du propriétaire** (trousseau) : les requêtes partent sous son compte GitHub, sans `GITHUB_TOKEN` dans l'environnement. Rien ne sera installé ni exécuté depuis l'extérieur : seuls des textes de réponse d'API seront lus. J1 ne mesure pas ce que Tetragon voit sous Kata.

Le script reprendra la fonction `sante()` de [`j1-releve.sh`](../../13b-ort-scancode/j1-releve.sh) de la 13b. Il sera écrit après l'accord et commité avant le passage. Les réponses brutes resteront sous `~/.cache` (hors git), puis seront effacées. Les journaux ne contiendront aucun identifiant de personne : auteurs et fusionneurs comptés, pas nommés.

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | Tetragon (`cilium/tetragon`) a publié une release dans les 3 derniers mois | haute | `j1-tetragon.log` |
| P2 | L'API Scorecard rend « n/d » pour Tetragon (doc 00, ligne 378) | moyenne | `j1-tetragon.log` |
| P3 | Tetragon a un SECURITY.md (à la racine ou sous `.github/`) | moyenne | `j1-tetragon.log` |
| P4 | Le compte humain le plus actif fait moins de la moitié des commits des 90 derniers jours | basse | `j1-tetragon.log` |
| P5 | La documentation de Tetragon, à la dernière étiquette, ne décrit pas l'observation des processus dans une VM Kata ou gVisor | basse | `j1-tetragon.log` |
| P6 | Le dépôt `in-toto/attestation` contient un prédicat `runtime-trace`, en version 0.x | moyenne | `j1-intoto.log` |
| P7 | Ni la spécification du prédicat ni la documentation de Tetragon ne nomment un producteur de `runtime-trace` à partir de Tetragon : le convertisseur serait à écrire | basse | `j1-intoto.log`, `j1-tetragon.log` |
| P8 | La configuration du noyau invité de Kata 4.3.1 active eBPF (`CONFIG_BPF_SYSCALL=y`) mais pas BTF (`CONFIG_DEBUG_INFO_BTF`) | basse | `j1-kata.log` |

**P5, P7 et P8 comptent le plus** pour les points 2 et 4 du cadrage. Aucune ne mesure ce que Tetragon voit réellement : c'est l'objet d'un jalon suivant, avec installation, sur accord.
