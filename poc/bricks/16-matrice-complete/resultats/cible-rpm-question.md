# Brique 16 : que faire après Ubuntu 24.04, question préparée à sec le 29/12/2026

Lectures locales seulement : le dépôt, git et [`chrono.tsv`](chrono.tsv). Ni réseau, ni VM, ni `kubectl`, ni Zot, ni Grafana.

Cette question porte aussi la **décision des 2×** promise avant toute cible rpm ([`deux-fois-question.md`](deux-fois-question.md)).

## Où en est la matrice

Seuil (README racine) : « debian-12, ubuntu-24.04, alma-9, centos-stream-10 ; EL8 documenté ».

| Cible | État |
|---|---|
| debian-12 | Faite, rejeu et VSA compris |
| ubuntu-24.04 | **Close avec réserves** le 29/12 ([bilan](u24-bilan.md)) |
| alma-9 | Clés et sources lues (J1, J2), image au doc 04 (« À surveiller ») ; aucune construction |
| centos-stream-10 | Idem, verdict sur appuis partiels ; aucune construction |
| EL8 documenté | Non fait |

## Temps

Mesuré par [`temps-16.py`](../temps-16.py) ([sortie](temps-16-2912.log)), jusqu'au commit de clôture `1354160e`. « Effort » suit la méthode de la 05 : somme des écarts d'au plus 1 h entre commits touchant le dossier. Le contrôle sur la 05 redonne son relevé (185 commits, 24,89 h). C'est un ordre de grandeur, pas un temps de travail relevé.

| Plage | Horloge | Effort |
|---|---|---|
| Brique 16 entière, depuis le 04/12 | 584,6 h | 64,1 h |
| dont avant Ubuntu (relevés, auto-amorçage, Debian 12) | 142,4 h | 33,5 h |
| dont Ubuntu, du choix à la clôture | 442,1 h | 30,6 h |
| « Finir Ubuntu », de la réponse du 18/12 à la fin du rejeu | **253,3 h** | 17,1 h |
| Debian 12, du cadrage à la première tâche | 4,3 h | 4,1 h |

- Estimation : 4 pw, soit 160 h ; seuil des 2× : 320 h (40 h par pw, convention de la session).
- **En horloge, le seuil est dépassé** (nuits, pauses et attentes comprises). **En effort ainsi mesuré, l'estimation ne l'est pas.**
- **Mes prévisions d'horloge ont été mauvaises** : « Finir Ubuntu » était annoncé entre 31 et 80 h, et en a pris 253,3.

## Ce que coûte une première cible rpm

Lu dans le dépôt, rien n'est mesuré :

1. **Rejeu rpm dans `sc-replay` : jamais fait**, pour aucune distribution. Le rpm Rocky 9 de la 05 n'a pas non plus de VSA (recherche du 10/12, [`cible-suivante-question.md`](cible-suivante-question.md), non refaite). La première cible rpm paie l'outillage (mock dans la VM, transport de la fermeture, politique de rejeu) ; il pourrait ensuite servir à Rocky 9.
2. **Sources figées** : l'ADR 0002 ne couvre que Rocky 9.7. Un additif sera nécessaire, comme pour Ubuntu.
3. **Amorce** : l'image native, voie retenue le 04/12. Son digest n'est pas épinglé, et la tirer demandera un accord de téléchargement nommé. Repli par l'image Rocky 9 en service, non mesuré.
4. **Clé de la distribution** : venue d'une seule source, pour les deux cibles (J2).
5. **Go et Node** : versions et santé non lues pour ces deux distributions. Le spec demande `golang >= 1.24` et `nodejs`. Pour Ubuntu, le nodejs de la distribution a été jugé « Risqué » et remplacé par Node amont ; la même question se posera.
6. **Tâches, politiques réseau, porte, scan** : à décliner depuis la 05, avec signatures et poses, chacune sous accord.
7. **La porte ne juge pas la construction ni la fermeture du rpm comme celles du deb** : `porte.rego` ne nomme que `construire-image` et `construire-deb` (ligne 55), `preparer-entrees` et `preparer-deb` (lignes 123 et 124). Pour un rpm, elle n'exige donc ni Kata ni préparation, et ne lit pas la fermeture. C'est un trou déjà écrit par la 05 (`m4c-predictions.md`, ligne 198). L'étendre serait un changement de politique, à décider par le propriétaire.

En plus, pour CentOS Stream 10 : une distribution continue, pour laquelle le doc 00 rend un instantané local obligatoire, et une racine EL10 à construire avec des outils EL9 en cas de repli.

## Une dépendance d'ordre

La bascule de Hermeto vers closure a été préparée à sec par l'autre session et remise « après Ubuntu 24.04 ». Elle n'est pas décidée. D'après son cadrage (`cadrage-mise-en-service.md`, commit `45fd11f6` de sa branche, lu en partie), les pipelines du deb et du rpm épinglent la fermeture des sources et seraient à signer de nouveau. Si cette bascule doit avoir lieu, mieux vaut la trancher avant la première construction rpm. Elle ne gêne pas un cadrage à sec. C'est une question à part, à poser.

## Question

« Que fait-on de la brique 16 maintenant ? »

| Option (libellé) | Contenu | Prix |
|---|---|---|
| **« AlmaLinux 9 (Reco.) »** | Cadrage à sec seulement : inventaire de ce qui se reprend de la 05, dessin du rejeu rpm, étapes chiffrées. Au sens des 2×, cela vaut « continuer » **pour ce cadrage seul, borné à 5 h d'effort** | Au plus 5 h d'effort, puis **nouvelle décision, chiffrée, avant tout lancement**. La cible entière n'est pas chiffrée ici |
| « CentOS Stream 10 » | Même cadrage et même borne, pour EL10 | Toutes les inconnues d'AlmaLinux, plus la distribution continue |
| « Clore la 16 » | Clôture avec écart : deux cibles sur quatre, aucune cible rpm, EL8 non documenté | **Seuil non atteint**, écrit tel quel ; le rejeu rpm reste sans preuve |
| « Pas maintenant » | La 16 reste ouverte, sans travail | Le dépassement court toujours |

La borne de 5 h vient de Debian 12 : 4,1 h d'effort du cadrage à la première tâche, arrondies au-dessus. Le rpm n'a pas d'équivalent mesuré ; à 5 h, le cadrage s'arrête là où il en est et la décision revient au propriétaire.

## Recommandation

**« AlmaLinux 9 (Reco.) »**. C'est la distribution la plus proche de Rocky 9, déjà construite dans la 05 : elle isole l'inconnue du rejeu rpm au lieu d'y ajouter EL10. La réponse n'engage que de la lecture et de l'écriture dans le dépôt.

## Hors de la question

- **EL8 documenté** : aucune option ne le traite, sauf la clôture, qui le constaterait non fait. Il reste dû.
- **Poussée** des commits locaux : question à part.
- **VEX** : échéance le 31/12 vers 20:09Z, sans effet sur la porte tant qu'aucun KEV n'est trouvé ; **scan du deb noble** à refaire avant le 04/01/2027 vers 21:51Z (réserves 5 et 7 du [bilan](u24-bilan.md)). Les deux demandent les VM, donc un accord.
- **Dossiers de banc** d'Ubuntu à effacer : à annoncer d'abord.

## Relecture

Le conseiller a relu un premier jet avant le commit : décision des 2× non portée, mesure de temps non archivée, Node oublié, deux affirmations sur closure à marquer. Les corrections, la ligne sur la porte et la borne de 5 h sont faites ensuite, **non relues**.

## Réponse

« 3 », verbatim, à 2026-12-29T06:46:32Z : **« Clore la 16 »**. La recommandation était « AlmaLinux 9 (Reco.) » ; elle n'est pas suivie. La clôture est écrite dans le [README](../README.md#clôture-29122026).
