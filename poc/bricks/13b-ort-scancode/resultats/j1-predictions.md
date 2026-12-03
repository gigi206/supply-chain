# Brique 13b, J1 : prédictions (écrites avant le passage)

Accord : « Lance J1 (Recommandé) », réponse du propriétaire à 2026-12-03T18:15:16Z, sur la question « Je lance J1 de la 13b, le relevé à distance en lecture seule (santé d'ORT et de ScanCode toolkit, forme de leurs releases, fonctionnement hors réseau) ? ». Prédictions écrites avant l'accord (commit `5951f1db`), inchangées. J1 sort vers deux hôtes : `api.securityscorecards.dev` et `api.github.com`. Rien ne sera installé ni exécuté depuis l'extérieur : seuls des textes de réponse d'API seront lus.

Script : [`j1-releve.sh`](../j1-releve.sh), écrit après l'accord, sur le modèle de celui de la 11 (étapes `ort` et `scancode`), et commité avant le passage. `gh` sera lancé sans `GITHUB_TOKEN`, et curl sans `-L`. Les réponses brutes resteront sous `~/.cache` (hors git). Les journaux ne contiendront aucun identifiant de personne : les auteurs et les fusionneurs seront comptés, pas nommés.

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
