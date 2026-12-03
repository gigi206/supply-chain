# Brique 13b, J1 : prédictions (écrites avant tout passage, non lancé)

J1 n'est pas lancé. Il demande un accord nommé, parce qu'il sort vers deux hôtes : `api.securityscorecards.dev` et `api.github.com`. Rien ne sera installé ni exécuté depuis l'extérieur : seuls des textes de réponse d'API seront lus.

Le script sera écrit sur le modèle de [`j1-releve.sh`](../../11-builder-bootstrap/j1-releve.sh) de la 11 (étapes `ort` et `scancode`), avant le passage, et commité avec lui. `gh` sera lancé sans `GITHUB_TOKEN`, et curl sans `-L`. Les réponses brutes resteront sous `~/.cache` (hors git). Les journaux ne contiendront aucun identifiant de personne : les auteurs et les fusionneurs seront comptés, pas nommés.

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | ORT (`oss-review-toolkit/ort`) a publié une release dans les 30 derniers jours (le doc 00 note des majeures chaque semaine) | haute | `j1-ort.log` |
| P2 | L'API Scorecard rend un score pour ORT, au moins 6 (6,3 au 28/10) | moyenne | `j1-ort.log` |
| P3 | ORT n'a toujours pas de SECURITY.md | moyenne | `j1-ort.log` |
| P4 | La dernière release d'ORT ne porte aucune pièce de signature ni de provenance (`.sig`, `.pem`, `.intoto.jsonl`, bundle) | basse | `j1-ort.log` |
| P5 | L'API Scorecard rend « n/d » pour ScanCode toolkit (`aboutcode-org/scancode-toolkit`), comme au 28/10 (doc 00, ligne 378) | moyenne | `j1-scancode.log` |
| P6 | **La dernière release stable de ScanCode toolkit a plus de 6 mois.** Le doc 00 la date de 01/2026, avec une v33 en RC. Le critère « release ≤ 6 mois » du doc 04 (§1) ne serait plus tenu par une release stable, ce qui suffit à « À surveiller », son verdict actuel. La règle « Risqué » du doc 04 est « aucune release depuis plus de 12 mois » : si P6 tient sans release depuis 01/2026, ScanCode s'en approche. Qu'une RC compte comme release n'est écrit nulle part | moyenne | `j1-scancode.log` |
| P7 | La release de ScanCode toolkit publie des archives pour Linux, une par version de Python, avec un fichier de sommes | basse | `j1-scancode.log` |
| P8 | ORT, à sa dernière étiquette, demande Java 21 ou plus | basse | `j1-ort.log` |
| P9 | La documentation d'ORT, à cette étiquette, décrit un analyzer qui appelle les gestionnaires de paquets, et un fournisseur de curations ClearlyDefined actif par défaut, qu'on peut désactiver | basse | `j1-ort.log` |

**P6 compte le plus.** *Lecture de la session* : si elle tient, la date exacte de la dernière release, stable ou RC, dit combien de temps ScanCode reste hors de la règle « Risqué » du doc 04, qui l'interdirait. Le verdict reste une décision du propriétaire, comme pour ko à la 11.
