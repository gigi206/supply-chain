# yarn 2+ par le vrai registre : verdicts des rejeux 28 et 29

Le cadrage, les décisions, les mesures d'avant code et les témoins sont dans [cadrage-yarn-registre.md](cadrage-yarn-registre.md).
Décisions du propriétaire du 2026-12-07 :
- DY1 « Comme gomod » (11:19:59Z) ;
- DY2 « Complément » (11:19:59Z) ;
- choix de session validés (11:33:04Z) ;
- portes du cœur « Refuser » (12:00:35Z).

Code `0eacace4`. Rejeu complet 28 sur `2031f296`, de 2026-12-07T12:28:54Z à 13:16:17Z, code 0, binaire `ccf1d2bc`
([resultats/rejeu-final-28.log](resultats/rejeu-final-28.log)). Il a été comparé ligne à ligne au rejeu 27, après normalisation
du dossier, des heures, des durées et des noms temporaires.

## Verdicts des prédictions du rejeu

| N° | Prédit | Mesuré |
|---|---|---|
| YR1 | façade, Traefik : code 0, 622 zips égaux à Hermeto, 42 entrées sans zip, pas de `deps/npm` | **conforme** : « 619 zips equal to yarn.lock, 3 conditional checked against the supplement ; 42 conditional entries without zip », 622 sur 622 égaux à Hermeto, `deps/` = `yarn` |
| YR2 | construction hors réseau : 426 entrées | **conforme** |
| YR4 | Y2 et Y3 : refus | **conforme** : Y2 code 1 sans `bom.json` (YN0018), Y3 refus à la construction (YN0018) |
| YR6 | canaris A, B, C inchangés | **conforme** : A 5 exécutions, toutes de yarn, aucune commande de paquet ni canari ; B 2 `postinstall` sur 2 et les deux canaris quand la protection est coupée ; C 4 refus en code 8 sans lancer yarn, 2 témoins |
| YR8 / NX3 | mandataire : yarn passe sous `unshare -rn` par les nouvelles captures | **conforme** : base code 0, mesure (`unshare -rn`) code 0, 622 requêtes en 200, 622 fichiers, 619 composants marqués, sortie identique hors marque |
| YR9 | W1 à W7 et W11 tenus | **conforme** |
| YR10 | pièce R : seule `yarn-traefik` change de référence ; lecteurs 0 ÉCART | **conforme** : 43 cas égaux sur 43 (`yarn-traefik` face à Hermeto : 622 zips mêmes noms et octets, 0 refus) ; lecteurs 251/0 et 13 980/0, sondes sans écart |
| YR11 | un témoin unitaire par règle de refus | **conforme** : 17 paquets de tests Go (16 avant, plus `licenses`) |
| YR12 / B6 | archive conditionnelle altérée pour tous : refus par le complément | **conforme** : code 5, aucun `bom.json` |
| B7 | archive altérée pour yarn seul : refus par la seule comparaison | **conforme** : code 5, « LICENSE: content differs between the archive and the zip » |
| B8 | mandataire de banc sans altération : 622 zips égaux à Hermeto | **conforme** : 619 demandes de yarn, 3 de closure |
| YR13 | `closure env` sert yarn 2+, construction hors réseau | **conforme** : quatre variables, 426 entrées |
| YP4 | façade nouvelle sous un parent piégé : aucun canari | **conforme**. YF0 dans le rejeu, avec le binaire nouveau : code 0, aucun canari, `bom.json` écrit |
| N-TOFU | inchangé | **conforme** : oracle 2, go 2, 45 refus égaux, sources intactes (7 témoins sur 7) |

Les mesures d'avant code (YR-A à YR-E, YR-A4 à YR-A8, YR-C2, YP0 à YP3, YE0 à YE2, YC0 et YC1, YS) sont rejouées dans le
rejeu avec les mêmes verdicts. Les comptes de connexions varient d'un passage à l'autre (port 443 : 38 puis 32 et 33 pour B ;
port 53 : 46 puis 50 pour E1), toujours vers le seul `registry.yarnpkg.com`.

**Lignes changées hors prédiction**, toutes expliquées :
- commit, binaire, commits des sources de banc ;
- nombre de paquets de tests (17) ;
- captures vérifiées (3 842 fichiers au lieu de 5 094, recapture B4) ;
- requêtes du mandataire pour yarn (622 au lieu de 1 277) ;
- W6 : `generate-env` écrit 4 lignes au lieu de 10, car `deps/npm` n'existe plus et les variables npm ne sont plus posées.
  La construction W6 passe ;
- les lignes de journal yarn de W1 et W2 (« 6 » et « 4 zips … checked against the supplement », sans « archives served ») ;
- lignes instables déjà connues : distribution de l'oracle au banc C13, heures et noms temporaires de Hermeto, commits des
  `vcs_url` de `c2_backends`.

## Ce qui change pour l'utilisateur de closure

- **yarn 2+ est téléchargé par le vrai yarn**, dans `closure fetch` comme dans la façade. Le registre est le mandataire du type
  `yarn` s'il y en a un, sinon `https://registry.yarnpkg.com`. Les clés de registre du projet restent refusées.
- **Forme** : `deps/yarn/cache` (zips de yarn), comme Hermeto, et plus de `deps/npm` pour yarn 2+. `closure.json` liste des
  zips, avec la preuve `["sha512", "yarn.lock"]`, ou `["sha512", "supplement", "contents equal to the archive"]` pour un zip
  conditionnel.
- **Portes dans le cœur** : un projet yarn 2+ avec `link:`, `portal:`, `file:`, git, https, `exec:` ou sans `packageManager`
  yarn 4 est refusé par `closure fetch` avant tout lancement de yarn. Aucun cas du banc ne bascule.
- **Zips conditionnels** : le complément reste exigé pour toutes les entrées conditionnelles. closure retélécharge les archives
  des zips que yarn a écrits, les contrôle contre le complément, puis compare leur contenu au zip. Tout ce qui ne se lit pas fait
  refuser.
- **SBOM** :
  - SHA-256 du zip et SHA-512 de `yarn.lock` pour les entrées avec somme ;
  - le seul SHA-256 du zip pour les 3 conditionnels ;
  - **ni empreinte ni licence** pour les 42 paquets des autres architectures, faute de fichier. La perte de licence n'était
    pas nommée dans la question validée ;
  - les licences des autres composants sont égales à celles d'avant, lues dans le `package.json` du zip.
- **`closure env`** pose les quatre variables de Hermeto pour yarn 2+.
- **Défaut du chapitre du 04/12, corrigé en deux temps** : yarn cherche son fichier de réglages dans tous les dossiers parents
  de sa copie, placée sous la sortie. Sur le binaire validé `b5bbbb4a`, un `.yarnrc.yml` d'un parent était lu : son `yarnPath`
  s'exécutait **avant** le refus (YF0), et ses greffons étaient chargés (YP1).
  - **Première correction**, au rejeu 28 : un nom fixe (`.closure-yarnrc.yml`). Elle **ne tenait pas**. Un parent qui porte ce
    nom fait charger son greffon (YP5). Quand la sortie est dans les sources, ce que rien n'interdit, c'est le projet lui-même
    qui fournit le parent : son greffon s'exécutait au prefetch, avec code 0 (YP6, binaire `ccf1d2bc` du rejeu 28).
  - **Correction en vigueur** (`860dccba`, rejeu 29) : le nom est tiré au hasard à chaque lancement
    (`.closure-yarnrc-<32 hex>.yml`). YP7 : même piège, aucun canari.
  - Le reste tient : `YARN_IGNORE_PATH`, `COREPACK_ENV_FILE=0` (pas de `.corepack.env`) et `injectEnvironmentFiles` vide (pas de
    `.env.yarn`). Dans Konflux, les parents de la sortie ne sont pas les sources, et qui peut y écrire n'est pas mesuré. Le
    défaut n'est pas présenté comme une faille.

## Écarts et limites nommés

- yarn **suit une redirection** hors du préfixe du registre ou du mandataire (YR-C), comme go (GM36). La liste d'hôtes de
  closure ne s'applique pas à ses connexions. Mesuré sans mandataire : seul `registry.yarnpkg.com` est joint.
- yarn ne renvoie pas l'identifiant du registre à un autre port après une redirection (YR-C2). Un autre nom d'hôte n'est pas
  mesuré. La façade refuse de toute façon les identifiants de mandataire.
- Les hôtes de corepack ne sont pas mesurés : au banc, corepack ne joint rien (`COREPACK_ENABLE_NETWORK=0`, yarn en cache).
- `enableHardenedMode` (métadonnées demandées au registre) et `supportedArchitectures` (plus de zips conditionnels, chacun
  contrôlé par le complément) restent admis. `packageExtensions` est arrêté par `--immutable`.
- Le contrôle de bout en bout de la comparaison ne porte que sur Traefik (3 paquets, archives de 3 et 4 fichiers). Un paquet
  à liens symboliques ou dont yarn réécrirait un fichier est refusé par règle, sans cas réel mesuré.
- `.env.yarn` : son effet mesuré se limite à l'interpolation des réglages (YE2), et il est coupé.
- La comparaison refuse une archive dont les fichiers ne sont pas sous `package/`. Certains paquets npm anciens ont un autre
  dossier de tête : un tel paquet conditionnel serait refusé (échec fermé), sans cas réel mesuré.

## Défauts du banc trouvés en route

- `yarn_projet.sh` : compte de demandes faux au premier passage (`grep -c … || echo 0`).
- `yarn_temoins.sh` : yarn reconnu à tort par un `User-Agent` `yarn/`. Il envoie celui de `got`, et B7 ne prouvait rien au
  premier passage.
- `nexus_capture.sh` : un `admin.secret` périmé (volume retiré au chapitre gomod) a fait échouer la configuration de Nexus, et
  `| tail -1 || exit 1` a masqué l'échec. Captures fausses effacées, manifeste restauré, puis le script a été corrigé.
- Un commit (`831d4ae5`, six lignes du cadrage) a été fait sans `tools/secrets-depot.sh`. Il a été relu ensuite : aucun secret.

## Restes nommés, hors du chapitre

- `SSL_CERT_DIR`, `HTTPS_PROXY` et `NO_PROXY` ne sont pas transmis à yarn (comme pour go).
- Q7 : l'image de prefetch doit porter node, corepack et la version de yarn épinglée.
- yarn 2 et 3 restent refusés.

## Rejeu 29 (après la relecture du conseiller sur le rejeu 28)

Correction du nom des réglages, portes de yarn 2+ placées avant `Read` (aucune demande d'index pip avant elles), et code 8
gardé quand une porte se lève dans `Fetch`. Rejeu complet 29 sur `860dccba`, de 2026-12-07T13:25:30Z à 14:09:47Z, code 0,
binaire `a18f32b4` ([resultats/rejeu-final-29.log](resultats/rejeu-final-29.log)), aucun KO.

| N° | Prédit | Mesuré |
|---|---|---|
| YP7 | YP6 avec le binaire corrigé : aucun canari | **conforme** : code 0, 0 refus, aucun canari. YP5 (yarn seul, nom fixe) garde son canari, et documente le mécanisme |
| B9 | `CLOSURE_CACHE` garni des 3 archives : toujours 3 demandes du client de closure | **conforme** : 619 demandes de yarn, 3 de closure, « the cache is not read for yarn 2+ » |
| YS8 | lien symbolique dans le paquet : code 8, yarn jamais lancé | **conforme** : code 8, 0 exécution de yarn, « symbolic links in the package are not copied » |

Toutes les lignes du rejeu 28 sont tenues de nouveau. Lignes changées face au rejeu 28, hors des trois prédictions :
- commit, binaire, commits des sources de banc ;
- comptes de connexions de YR-B et de E1 ;
- lignes instables connues : nom temporaire de Hermeto (`local-racine`), distribution de l'oracle au banc C13, sortie
  partielle de Hermeto sur `fichier-dossier` (C14), commits des `vcs_url` de `c2_backends`.

## Validation

Réponse « Je valide » (relevé `date -u` juste après la réponse : 2026-12-07T14:14:25Z) à une question qui nommait aussi la perte de
licence des 42 paquets et le défaut des parents, avec sa correction en deux temps. Le chapitre est clos.
