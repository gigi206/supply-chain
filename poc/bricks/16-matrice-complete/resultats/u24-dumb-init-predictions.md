# Brique 16, Ubuntu 24.04 : relevé de santé de `dumb-init` (préparé à sec)

Écrit le 25/12/2026, avant toute requête.

**Accord** : question posée le 25/12 à 19:50:38Z, réponse « 1 » à 19:51:30Z (journal de la session), soit « **Lancer relevé (Reco.)** ».

**Script** : [`u24-dumb-init.sh`](../u24-dumb-init.sh), écrit après l'accord, essayé à blanc avec un faux `curl`, relu par le conseiller sur `23ea66c4`. Retouches faites ensuite, non relues : arrêt par hôte ; code imprévu compté « n/d » en écart, sans arrêt ; date des étiquettes par les commits déjà lus ; auteurs par année.

## Pourquoi

- sbuild 0.85.7, celui de la racine noble, installe `dumb-init` dans le chroot à chaque construction en mode `unshare` (`Sbuild/Build.pm`, lignes 829 à 831). La compilation du deb tourne sous lui (`Build.pm`, ligne 2600 ; `Sbuild/ChrootUnshare.pm`, ligne 288).
- C'est donc un outil du **chemin critique** de la cible, et le doc 04 ne le connaît pas.
- Règle du propriétaire : « N'utilise que des projets actifs et maintenus, selon les verdicts de docs/04 : rien de « Risqué ». »
- Le verrou de [L2](u24-l2-predictions.md) reste « candidat » tant que ce verdict n'est pas inscrit, et P ne commence pas.

## Déjà lu, sans réseau

| Fait | Source |
|---|---|
| Version 1.2.5-3, dans `noble/universe` seul ; rien dans `noble-security`, `noble-updates` ni `noble-backports` | index du cache `16/u24`, à T |
| Seul paquet de `universe` dans le verrou candidat (153 lignes) | [L2](u24-l2-predictions.md), LU-10 |
| Paquet de 13 626 octets ; seule dépendance : `libc6` | même index |
| Amont : `Yelp/dumb-init` sur GitHub | champ `Homepage` |
| sbuild 0.89.3 (chaînes trixie et bookworm) ne le cite plus | copie du chroot lintian de la 06 |

## Relevé proposé

Sept requêtes, plus une reprise au plus par requête sur 5xx ou 000, en lecture anonyme (`curl -q`, HTTPS seul, sans `-L`), vers **deux hôtes** :

| Hôte | Chemin | Ce qui est retenu |
|---|---|---|
| `api.github.com` | `/repos/Yelp/dumb-init` | archivé ou non, date du dernier push |
| `api.github.com` | `/repos/Yelp/dumb-init/releases?per_page=5` | étiquettes et dates |
| `api.github.com` | `/repos/Yelp/dumb-init/tags?per_page=5` | étiquettes |
| `api.github.com` | `/repos/Yelp/dumb-init/commits?per_page=100` | date du dernier commit, étendue des 100 derniers, nombre d'auteurs distincts (un compte, aucun nom) |
| `api.github.com` | `/repos/Yelp/dumb-init/commits?since=<date − 90 j>&per_page=100` | nombre de commits |
| `api.github.com` | `/repos/Yelp/dumb-init/security-advisories` | nombre d'avis publiés |
| `api.securityscorecards.dev` | `/projects/github.com/Yelp/dumb-init` | score et date |

- Arrêt sur 403 ou 429, et sur 5xx ou 000 après la reprise. Un 404 de Scorecard vaut « n/d » et n'arrête rien. Une redirection n'est pas suivie : elle est écrite et vaut écart.
- Les corps restent dans le cache `16/u24-dumb-init`, jamais dans git. Aucun nom ni adresse de contributeur n'est écrit : dates et nombres seulement.
- Aucun paquet n'est téléchargé, rien n'est exécuté.
- Le script est écrit après l'accord, commité, relu, puis lancé.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| DI-1 | Les sept réponses sont en 200, depuis les deux hôtes nommés | moyenne (Scorecard peut rendre 404) |
| DI-2 | La dernière release amont est la 1.2.5, vieille de **plus de 12 mois** | moyenne (souvenir, non vérifié) |
| DI-3 | Aucun commit, ou très peu, sur 90 jours | basse |
| DI-4 | Dépôt non archivé | basse |

## Lecture écrite d'avance

- **DI-2 tenue** : le doc 04 (§1) classe « Risqué → interdit » un projet sans release depuis plus de 12 mois. La question de verdict sera posée avec les faits, comme pour nodejs de noble. La ligne 24 du doc 04 prévoit aussi une pondération par la criticité et l'adoption.
- **DI-2 échouée** (release récente) : le cas de l'âge tombe. La copie d'Ubuntu, sans correction depuis la sortie, se juge alors comme celle de mmdebstrap ([grille](verdict-u24-mmdebstrap.md), « À surveiller »).
- **Dépôt archivé** : cas « Risqué » à lui seul.

## Ce qu'un verdict « Risqué » coûterait

Les pistes sont lues, aucune n'est éprouvée ni proposée ici :
- **un autre sbuild dans la racine noble** : la racine change, donc T et B sont à refaire. D'après le changelog de sbuild (copie locale, chroot lintian de la 06), `dumb-init` entre en 0.85.7 et est encore touché en 0.85.11. **0.85.10 (`noble-updates`) devrait donc le demander aussi** (déduit). Le changelog ne dit pas quand il disparaît : pour 0.88.3 (`noble-backports`), ce n'est **pas établi** ; en 0.89.3, il n'y est plus. Ces deux poches ont été écartées le 10/12 ;
- **un autre mode de chroot** que `unshare` : la dépendance n'est ajoutée que dans ce mode. L'effet sur le pod n'est pas évalué ;
- **retirer la cible** Ubuntu 24.04.

La question de sortie ne se posera qu'après le verdict, dans un envoi à part.

## Relectures

Le conseiller a demandé ce relevé avant l'écriture, puis a relu ce texte sur `6582ff3e`. Retouches faites ensuite, **non relues** : 100 commits et compte des auteurs, 404 de Scorecard, une reprise nommée, lecture du changelog de sbuild.

## Résultat (25/12/2026) : relevé fait, 0 écart

Passage unique, de 19:53:32Z à 19:53:35Z, sur `1f77c74a` ([journal](u24-dumb-init.log)) : 7 requêtes, aucune reprise, aucun arrêt.

| N° | Issue | Mesure |
|---|---|---|
| DI-1 | **tenue** | sept réponses en 200, depuis les deux hôtes nommés |
| DI-2 | **tenue** | dernière release : v1.2.5, publiée le 2021-02-02, soit **2 151 jours** ; première étiquette égale à la première release |
| DI-3 | **tenue** | 0 commit sur 90 jours ; le dernier est du 2026-04-02 (267 jours), le précédent du 2022-12-05 |
| DI-4 | **tenue** | dépôt non archivé |

Autres mesures :
- Scorecard **3,1** (relevé du 2026-11-30) : `Maintained` 0, `Security-Policy` 0, `Signed-Releases` 0, `Code-Review` 6 ;
- aucun avis de sécurité publié par le dépôt ; aucune signature ni provenance parmi les fichiers des cinq dernières releases ;
- 12 auteurs distincts sur les 100 derniers commits (2018 à 2026), robots compris ; un seul commit depuis 2022, qui ajoute un workflow de revue de sécurité ;
- propriétaire : une organisation ; licence MIT ; 34 tickets et PR ouverts.

**Lecture écrite d'avance, appliquée** : DI-2 tenue, donc le cas « aucune release depuis plus de 12 mois » du doc 04 est **réalisé à la lettre**, pour le projet entier. La [grille du verdict](verdict-u24-dumb-init.md) a été posée au propriétaire, qui a répondu « Risqué » le 25/12 à 20:04:03Z.
