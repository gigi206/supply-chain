# bundler téléchargé par le vrai gem : verdicts

Prédictions et mesures avant le code : [cadrage-bundler-binaire.md](cadrage-bundler-binaire.md). Ses tableaux portent déjà
les verdicts des phases 1 à 5, de G4 à G7, de l'essai de la façade (FE) et de PP-1. Ce fichier juge le rejeu 38 face aux
prédictions écrites avant les changements des bancs (`601ed5a9`), puis le rejeu seul du banc des témoins MT après
correction du témoin MT-403 du client.

## Rejeu 38 (`banc/rejeu_final.sh` sur `caa73a08`, 2026-12-11T14:26:27Z → 15:38:24Z, code 0)

Journal : [resultats/rejeu-final-38.log](resultats/rejeu-final-38.log) (`$HOME` remplacé par `~`). Binaire
`ced9cf466f1bbdc7…`, le même que l'essai de la façade. Captures avec index vérifiées par leur manifeste : 564 fichiers
(282 captures, corps et `.meta`).

### Verdicts des prédictions

| Ligne | Prédiction (`cadrage-bundler-binaire.md`, rejeu 38) | Mesuré | Verdict |
|---|---|---|---|
| Fermetures | 4 cas Ruby égaux ; bilan 43 sur 43 | 43 sur 43 ; arturo 77 fichiers en 14,0 s, propshaft 86 fichiers en 48,3 s ; kamal et gemspec refusés comme l'oracle | **tenue** |
| Pièce E | « 84 gems now installed » et « mismatched checksums » inchangés | identiques au rejeu 37 | **tenue** |
| konflux bundler | base et mesure code 0 ; X2 `167 200` ; X1 83 fichiers, 83 marqués ; X6 0 | base et mesure code 0 ; X2 `167 200` ; X1 83 fichiers, 0 marqué sans mandataire, 83 avec, sortie identique hors marque ; X6 0 ; `bom.json` 84 composants (83 gems et le projet) | **tenue** |
| X5 `altere` | code 5, « sha256 digest mismatch » sur actionpack | code 5, « sha256 digest mismatch » sur `pkg:gem/actionpack@8.1.3` ; 167 réponses 200 | **tenue** |
| X5 `redirige` (relatif) | code 5 par plantage de `gem`, pas par une porte | code 5 ; « gem fetch failed … undefined met[hod] » (G4-R1) ; 10 réponses 200 et 1 302 | **tenue** ; libellé nommé ci-dessous |
| X5 `redirige-absolue` | code 0, `bom.json` écrit (recul nommé) | code 0 ; `bom.json` écrit (84 composants) ; 1 réponse 302 ; actionpack servi en 200 par le second mandataire (port 18444) | **tenue** : le recul est mesuré |
| X5 `sans-repli` (réseau ouvert) | code 5, un 404, aucune demande à rubygems.org | code 5 ; un 404 ; aucun `bom.json` ; « rubygems.org » absent du journal de la façade ; journal du mandataire : index, specs et gems du seul préfixe | **tenue** (l'absence de demande à rubygems.org est lue au journal et à l'échec, pas mesurée sur le réseau) |
| X5 du client (porteur pip) | `client-altere` code 5 digest ; `client-redirige` code 5 « redirect outside the reviewed list » ; `client-sans-repli` code 5, un 404 | les trois comme prédit (4, 3 + 1 302, et 1 404 réponses) | **tenue** |
| MT bundler | base `167 200/-` ; juste `168 200/juste`, sortie égale, 0 canari ; sans 83 `401/sans` ; faux 1 `401/fausse`, 0 canari | base `167 200/-` ; juste `168 200/juste`, sortie égale à la base (88 fichiers), 0 canari ; sans 83 `401/sans` ; faux 1 `401/fausse`, 0 canari | **tenue** |
| MT-403 bundler (`/gems/`) | code 5 ; 403 « au 5e fichier de la seconde invocation » ; 0 demande après ; gems d'avant écrites | code 5 ; 11 réponses 200 et 1 403 ; 0 demande après le 403 ; 4 gems écrites ; le refus nomme actionpack | **tenue** sur le fond ; **libellé faux** : le 403 tombe sur la 4e gem de la seconde invocation, la 5e au total (journal relu) |
| MT-403q bundler (spec `quick/`) | 156 demandes « juste » après le 403 ; actionpack seul refusé | 166 réponses 200 et 1 403 ; 156 « juste » après le 403 ; 82 gems écrites | **tenue** (prix validé) |
| MT-403 du client (porteur à deux sdists, mdurl interdit) | aucune demande avec identifiants après le 403 ; refus de pyjwt « after … 403 » si sa demande vient après | 1 demande « juste » après le 403 (sdist de pyjwt, 200) ; 0 refus « after … 403 » | **non tenue** : voir « Témoin MT-403 du client » |
| Durée | environ 4 min de plus que le rejeu 37 | 71 min 57 s contre 61 min 34 s : **10 min 23 s** de plus | **non tenue** : répartition par section non mesurable, le dossier du rejeu 37 est effacé ; cause non attribuée |

### Écarts face au rejeu 37, hors bundler

Chaque ligne différente du journal (dates, durées et heures retirées) a été relue face aux rejeux 30 à 37 :

- **ordre d'arrivée, déjà nommé** :
  - PW4b nomme une autre roue (la tâche qui prend la garde la première : `0e57db64`) ;
  - PW10 refuse 4 roues après l'échec, 326 écrites, contre 3 et 327 au rejeu 37. `pip.go` est hors du diff
    `55c64d32..caa73a08` : la plage nommée de l'état en vigueur (« 2 ou 1 », puis 3) s'élargit à 4 ;
- **comptes du vrai pnpm sous mandataire, variables d'un rejeu à l'autre** : MT-sans et MT-faux pnpm (2 ou 3 réponses 401,
  déjà 2 à 3 aux rejeux 35 à 37) ; MT-403 pnpm (482 réponses 200 et 1 demande après le 403, contre 308/0, 105/4 et 222/3
  aux rejeux 35 à 37) ; témoin `pnpm-altere` (512 réponses 200, contre 511, 501 et 517) ;
- **aléas connus de l'oracle** : « 2 sorties distinctes sur 4 passages » sur deux cas (déjà vu aux rejeux 30 à 36) ;
  `hermeto pnpm` nomme devlib au lieu de prodlib, et la sortie partielle de Hermeto en code 15 est vide (déjà vu, rejeux 30 à
  37) ;
- **valeurs propres à chaque rejeu** : commits des sources générées (« source : commit … », `vcs_url`), nom de dossier
  temporaire de Hermeto, temps de yarn et de pnpm ;
- `connexions par port` : 50 connexions 443 (46 à 73 aux rejeux 30 à 37).

Aucun de ces écarts ne touche une ligne de bundler. `pip.go` est inchangé ; `fetch.go` et `closure.go` ne changent que des
branches gem (diff `55c64d32..caa73a08` relu).

### Libellés nommés, non corrigés

- **Refus d'une invocation** : quand `gem` échoue, chaque gem restante est refusée par « gem: <sa gem>: gem fetch failed for
  <première gem de l'invocation> … » (`gem.go`:438, `its[0].File`). En X5 `redirige` et `sans-repli`, le refus d'actionpack
  cite donc `action_text-trix-2.1.19.gem`. La gem refusée est bien nommée en tête ; le second nom désigne l'invocation, pas
  la gem fautive. Corriger le texte changerait l'outil, donc un rejeu complet : laissé au propriétaire.
- **Durée** : 10 min 23 s de plus pour 4 min prédites (voir le tableau). Durées des rejeux archivés (`début` et `fin` des
  journaux) : 30 : 40 min 49 s ; 31 : 41 min 22 s ; 32 : 52 min 41 s ; 33 : 51 min 46 s ; 34 : 61 min 2 s ; 35 : 51 min 3 s ;
  36 : 59 min 19 s ; 37 : 61 min 34 s ; 38 : 71 min 57 s. La hausse du rejeu 38 est du même ordre que celles des chapitres
  précédents (+11 min 19 s au rejeu 32, +9 min 16 s au rejeu 34, +8 min 16 s au rejeu 36) ; sa part due à `gem` n'est pas mesurée.

## Témoin MT-403 du client

### Rejeu 38 : à vide par construction

Journal du témoin (rejeu 38) : `200 simple/mdurl/`, `200 simple/pyjwt/`, `403 …/mdurl-0.1.2.tar.gz`, `200
…/pyjwt-2.15.1.tar.gz`. Le client lance 8 téléchargements à la fois (`closure.go`, `launch`), et `network.go`:120-130 ne lit
`denied` qu'avant d'envoyer : pyjwt part en même temps que mdurl. La borne était écrite (`cadrage-pip-binaire.md`:540, « au
plus 8 en vol sinon (comme le client, `denied`) ») ; la prédiction l'a ignorée. Avec deux sdists, le témoin ne pouvait pas
montrer la garde. Depuis que MT-403 bundler vise `gem`, plus aucun passage ne montrait la garde `denied` après un 403 ; le
test Go `auth_test.go`:238-242 la juge pour 401 et 403.

### Correction du banc (`d5bf24b0`, prédiction `f8603e26` avant le changement)

Second porteur `pip-porteur-15` : les 15 sdists purs des captures pip, **annotated-types interdit** (première ligne, première
lancée). `pip-porteur` reste celui des témoins X5 du client, inchangés. Rejeu de `mandataires_temoins.sh` seul, sur le binaire
du rejeu 38.

### Passage du banc seul (2026-12-11T15:44:08Z → 15:56:17Z, `banc/mandataires_temoins.sh` sur `d5bf24b0`, code 0)

Journal : [resultats/mandataires-temoins-38b.txt](resultats/mandataires-temoins-38b.txt). Binaire du rejeu 38
(`ced9cf466f1bbdc7`).

| Prédiction (`f8603e26`) | Mesuré | Verdict |
|---|---|---|
| code 5 ; 15 index `200 juste` avant les sdists | code 5 ; 15 index servis avant le premier sdist | **tenue** |
| un `403 juste` sur `annotated_types-0.8.0.tar.gz` | un 403, 19e ligne du journal, **après** les 200 d'idna, id et mdurl | **tenue** |
| au moins un refus « not sent … after …annotated_types…: 403 » | **4** refus (sigstore-models, typing-extensions, typing-inspection, urllib3) | **tenue** : la garde `denied` est montrée |
| nombre de refus entre 6 et 14 | 4 ; 10 sdists écrits (4 + 10 = les 14 autres) | **non tenue** : les tâches de la première vague qui finissent avant le 403 (idna, id, mdurl) relancent aussitôt les entrées suivantes ; elles partent avant la pose de `denied`. Le compte dépend de l'ordre d'arrivée |
| au plus 7 demandes « juste » après le 403 au journal | 7 | **tenue** |
| 0 canari ; autres lignes égales au rejeu 38 à leurs aléas près | 0 canari ; seules MT-sans pnpm (2 contre 3 réponses 401), MT-403 pnpm (80 réponses 200 et 0 demande après le 403) et le texte tronqué des refus de yarn diffèrent | **tenue** (aléas déjà nommés) |

**Ce que le passage établit** : le client de closure n'envoie plus les identifiants après un 403, pour les demandes qui
n'étaient pas encore parties ; jusqu'à 7 demandes déjà en vol passent (8 téléchargements à la fois). Le nombre de refus varie
avec l'ordre d'arrivée, comme PW10 pour pip.

## Ce que le rejeu 38 établit

- Le vrai `gem` télécharge les gems sous la façade et sous `closure fetch`, avec et sans mandataire, et la sortie reste égale
  à l'oracle sur les 4 cas Ruby.
- La garde des identifiants tient comme décidé : mot de passe faux, une demande ; 403 sur `gems/`, arrêt ; 403 sur une spec en
  cours de groupe, 156 demandes avec identifiants justes (prix validé).
- Le recul sur les redirections absolues est mesuré (code 0, fichier gardé au bon digest).
- Deux prédictions n'ont pas tenu, la durée et le témoin MT-403 du client ; ce témoin a été corrigé par le banc seul, et la
  seconde prédiction fausse (compte des refus) tient à l'ordre d'arrivée.
- Rien de l'outil n'a changé depuis `caa73a08`.

## Validation

Réponses du propriétaire (relevé `date -u` juste après : 2026-12-11T15:59:35Z) :
- **« Je valide (Reco.) »** : chapitre validé, avec ses prix (recul sur les redirections absolues, 156 demandes après un 403
  sur une spec, environ 10 s par invocation, adresse `downloads/` gardée, ruby et rubygems 3.6 dans l'image de prefetch,
  gardes de `gem` et du client indépendantes), ses choix de session (rubygems 3.6 seul, `/etc/gemrc` refusé, `CLOSURE_GEM`
  et `CLOSURE_RUBY`, porteurs pip des témoins) et ses deux prédictions non tenues (durée, témoin MT-403 du client) ;
- **« Laisser nommé (Reco.) »** : le libellé de `gem.go`:438 reste un écart nommé, corrigé au prochain changement de l'outil.
