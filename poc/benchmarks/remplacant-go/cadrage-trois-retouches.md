# Les trois retouches décidées : liste SPDX 3.29.0, Maven `provided`, Go 1.27.5

**Décision** : « Confirmer et grouper (Reco.) », relevée le 2026-12-23T19:22:53Z (`verdicts-suite.md`, section 11) : trois retouches, un seul rejeu.
Cadrage et prédictions écrits le 2026-12-23T19:53:37Z, avant le code. Le binaire `c32c4143…` reste en vigueur jusqu'au rejeu.

## Ce qui est lu ou mesuré avant le code

- **Liste SPDX**, étiquette v3.29.0 de `spdx/license-list-data` : 740 licences (sha256 `47d1cc68…`) et **86** exceptions (`59ee7c15…`). Correction de la
  section 11 : à closure (729 et 85) il manque 11 licences **et une exception**, `Spelling-Provider-LGPL-exception` ; elle n'y était comptée que face à `main`.
- **Aucun générateur n'était commité** pour `ids.go`. Il l'est maintenant (`banc/spdx_ids.py`) ; témoin : il réécrit à l'identique le corps du fichier actuel
  depuis l'ancienne liste.
- **Le rejeu seul ne verrait rien** : aucun corpus ne porte `provided` ni les identifiants neufs. D'où un banc de témoins, `banc/retouches_spdx.sh`,
  joué d'abord sur le binaire en vigueur ([retouches-spdx-avant.txt](resultats/retouches-spdx-avant.txt)) : `provided` lu `build`, 0 identifiant neuf lu sur 12.
- **Go** : go.dev propose 1.27.5 et 1.26.12 (relevé du 2026-12-23T19:51:03Z).

## Choix d'écriture

1. `provided` devient une portée à part ; `system` **reste** `build` : la décision ne nomme que `provided`.
2. Une dépendance d'un greffon Maven reste `build`, quelle que soit sa portée écrite, comme aujourd'hui.
3. Le CycloneDX ne change pas : pour Maven, il ne porte aucune portée.
4. La liste des bancs suit celle de l'outil (`banc/spdx-license-list-3.29.0.json`, dans git) ; l'ancienne était hors git.
5. **Go 1.27.5 compile closure**, rien d'autre : le `go` que closure exécute pour gomod reste 1.27.3 dans les bancs. L'image suivra à son étape. Son installation demande
   l'accord du propriétaire.

## Prédictions

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| T1 | Portées lues : `provided -> provided` ; compile, runtime, test et system inchangées | une autre portée |
| T2 | Licences : 12 neuves lues sur 12, 3 connues sur 3, 0 fausse sur 2 | un autre compte |
| T3 | `maven_e2e` modifié : `PROVIDED` au-dessus de 0, `BUILD` sous 1756, leur somme au moins 1756 ; `RUNTIME` 1984, `TEST` 290, `DEPENDS_ON` 100 inchangés ; aucun type vide | un autre compte |
| T4 | Ce document est valide sous `spdx_controle.py` et sous le schéma officiel SPDX 2.3 | une faute |
| T5 | Sans verrou modifié, `maven_e2e` donne des SBOM identiques à l'octet à ceux de `c32c4143…` (à date fixée) | un octet d'écart |
| T6 | Rejeu complet : égal au rejeu 45 aux aléas connus près, plus les lignes du banc neuf | un autre écart |

## Verdicts des témoins (2026-12-23T19:55:40Z, binaire d'essai `cdba01a3…`, encore compilé par Go 1.27.3)

Journaux : [avant](resultats/retouches-spdx-avant.txt), [après](resultats/retouches-spdx-apres.txt). `go vet` et les tests Go passent.

- **T1, T2, T3, T4 tenues.** Dans le verrou modifié : `BUILD` 18 et `PROVIDED` 1738, soit 1756 ensemble ; `RUNTIME`, `TEST` et `DEPENDS_ON` inchangés.
- **T5 démentie, par une prémisse fausse.** La section 11 de `verdicts-suite.md` disait qu'aucun corpus ne porte `provided`, et je l'ai repris plus haut. C'est vrai des dépendances
  du projet, faux des **arbres de greffons** : le verrou `maven_e2e` d'origine y a 544 nœuds `provided`, comme `maven-core`, que Maven fournit au greffon.
  Sur ce verrou d'origine, 1464 relations passent de `BUILD` à `PROVIDED`. Rien d'autre ne change : mêmes couples, reste du SPDX égal, `bom.json` identique à l'octet.
- **Le choix 2 était mal écrit.** Seul le lien du projet **au greffon** est `build`, quelle que soit sa portée. Dans l'arbre du greffon, chaque lien suit sa portée écrite, avant comme après :
  `compile` donne `RUNTIME`, `provided` donne maintenant `PROVIDED`. C'est la décision prise à la lettre ; le code n'est pas changé.
- **T6 précisée avant le rejeu** : le SPDX de `maven_e2e` différera donc de celui du rejeu 45 par ces seules relations. Le journal du rejeu ne devrait pas bouger, hors banc neuf et aléas connus.

**Reste** : compiler avec Go 1.27.5 (installation à accorder), puis le rejeu complet (80 Go libres exigés). `c32c4143…` reste en vigueur.

## Additif (2026-12-23T20:01:39Z) : la façade, et un choix rendu au propriétaire

- **Façade** : l'en-tête du banc l'annonçait, la première version ne la jouait pas. Ajoutée et jouée sur les deux binaires (les deux journaux ci-dessus sont ceux de ce second passage).
  Mêmes comptes que le natif : `BUILD` 1756 avant ; 18 et `PROVIDED` 1738 après ; aucun type vide. Son SPDX est valide sous le schéma officiel, auquel il n'avait jamais été soumis.
- **Choix ouvert** : la décision a été prise sur « aucun corpus n'en porte ». Or, sur `maven_e2e` d'origine, 1464 des 1482 relations `BUILD` deviennent `PROVIDED`, toutes dans des arbres de greffons.
  Soit la portée écrite est gardée partout (ce que fait le code), soit `PROVIDED` est réservé aux dépendances du projet. À trancher avant le rejeu.
- **Go 1.27.5** : tâche mise à part (`outils:go-1.27.5`), pour laisser `outils:go-1.27` aux bancs qui lisent 1.27.3. `image_prefetch.sh` compile closure et embarque Go avec la même
  version : son résultat sur `c32c4143…` ne vaudra pas pour le nouveau binaire.

## Réponse du propriétaire (relevée le 2026-12-23T20:02:43Z)

**« Garder partout (Reco.) »**, à « Dans les arbres de greffons Maven, quelle portée écrit-on pour `provided` ? ». La portée du verrou est écrite partout, arbres de greffons compris. Le code
commité le fait déjà : rien à changer. Le choix ouvert ci-dessus est clos ; restent Go 1.27.5 et le rejeu.

## Go 1.27.5 : accord et prédictions (2026-12-23T20:06:16Z, avant l'installation)

**« Installer (Reco.) »**, à « J'installe Go 1.27.5 dans le cache du projet ? ». Tâche `outils:go-1.27.5` ; `banc/go_closure.sh` passera à cette version.

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| G1 | Le dossier extrait a l'empreinte de sum.golang.org, `h1:sPYjVmg/vHAi/rEghTfQ5CSKqd8QbAv6L5gH4KGPkms=` | une autre empreinte |
| G2 | `go vet` et tous les tests Go passent, sans réglage `GODEBUG` embarqué | un échec |
| G3 | Le binaire diffère de l'essai `cdba01a3…` ; deux compilations depuis deux dossiers sont identiques | même empreinte que l'essai, ou deux empreintes |
| G4 | Le banc de témoins rend le même texte qu'avec l'essai en 1.27.3 | une ligne d'écart |

### Verdicts (2026-12-23T20:11:07Z)

- **G1 tenue** : empreinte du dossier extrait égale à celle de sum.golang.org.
- **G2 tenue** : `go vet` sans remarque, 20 paquets de tests sur 20.
- **G3 tenue** : `a1f65bbb128ff760af857ad50aa2e91f40cc1e4cf89eced30770fce62edc5be8`, deux compilations identiques depuis deux dossiers.
- **G4 tenue** : le banc de témoins rend le même texte, natif et façade.

Les trois retouches sont donc codées. `a1f65bbb…` est le binaire **candidat** ; `c32c4143…` reste en vigueur jusqu'au rejeu complet.

## Rejeu 46 et mise en vigueur (2026-12-23T21:43:30Z)

Commit `f4183af0`, binaire `a1f65bbb…`, de 2026-12-23T20:19:20Z à 2026-12-23T21:40:04Z, code 0, 30 Go libres au plus bas : [rejeu-final-46.log](resultats/rejeu-final-46.log).
Comparé au rejeu 45 par `banc/rejeux_compare.sh`, puis chaque ligne différente confrontée aux rejeux 28 à 45.

- **T6 tenue.** 43 fermetures égales sur 43, SPDX 68 sans faute sur 68, CycloneDX 90 valides sur 90, 20 paquets de tests Go sur 20.
- **Banc neuf** : mêmes lignes que [retouches-spdx-apres.txt](resultats/retouches-spdx-apres.txt).
- **SPDX de `maven_e2e`** ([t6-maven-e2e-46.txt](resultats/t6-maven-e2e-46.txt)), ancien et nouveau binaires joués sur le même verrou : 1464 relations passent de `BUILD` à `PROVIDED`, rien d'autre ne
  change, et `bom.json` est identique à l'octet. La sortie du rejeu 46 est égale à celle du nouveau binaire, date mise à part.
- **Aléas, tous dans leurs plages** : yarn seul (32 connexions 443), `pnpm-altere` (508 demandes), MT-403 pnpm (271 réponses 200, 1 demande après le 403), MT-sans pnpm (3), PW10 (327 roues, 3 refus),
  PW4b (roue nommée par la garde), textes tronqués de yarn et de pnpm. MT-403 du client donne une combinaison neuve, 9 sdists et 5 refus : leur somme fait 14, comme à chaque rejeu, et
  chaque valeur est entre celles déjà vues (7 à 14, 0 à 7). Côté Hermeto : 3 sorties distinctes sur 4 passages (déjà vu deux fois) et le fichier partiel de `fichier-dossier`.
  Aucune valeur hors plage, donc rien à rejouer seul.
- **Identités propres à chaque rejeu** (relevé du 2026-12-23T21:45:31Z) : commit des dépôts de banc (`p.git@…` dans les `vcs_url`, les deux « source : commit ») et nom temporaire de « Hermeto npm hors » : une valeur
  différente à chacun des rejeux 28 à 46. La ligne de W6 n'est tronquée qu'un ou deux caractères plus loin.
- **Déjà là au rejeu 45, inchangé** : la ligne `X5 KO pnpm-redirige`, présente dans tous les rejeux qui jouent ce banc.

**Binaire en vigueur depuis le 2026-12-23T21:43:30Z : `a1f65bbb128ff760af857ad50aa2e91f40cc1e4cf89eced30770fce62edc5be8`**, à la place de `c32c4143…`. Copie :
`~/.cache/supply-chain-argo-l3/remplacant-go/en-vigueur/closure-a1f65bbb` (l'ancien reste à côté). Hermeto 0.64.0 reste en service.

**Reste ouvert** : l'essai d'image vaut pour `c32c4143…`, pas pour ce binaire ; il sera refait à l'étape de l'image.
