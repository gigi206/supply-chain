# 07d, étape 7 : VEX des 5 entrées chi du deb `734e2abd`, prédictions (note de 2026-11-27T09:17:32Z)

Modèle : le VEX chi de l'image `f5e6bcb0` (07c, étape 6 : mesure, brouillon, verdict, préalables, signature, scan après),
dont le texte a été validé et signé par le propriétaire le 24/11. Le VEX de l'ancien deb (`sample-app-deb-60f25f5c.json`) n'est
pas repris. Rien n'est signé à cette étape ; le brouillon attend la validation du propriétaire, puis un accord nommé.

## (a) mesure du binaire, prédiction

[`vex-go-binaire.sh`](../vex-go-binaire.sh), copie de `07c-reconstruction-go/vex-binaire.sh` (diff en tête du journal),
lancé par `mise exec -- bash poc/bricks/07d-deb-go126/vex-go-binaire.sh poc/bricks/07d-deb-go126/resultats/vex-go-binaire.log`.
Lecture seule : Zot en lecture anonyme, aucune requête hors du PoC (les fiches OSV sont retirées : étape à part, sur accord).

- scan signé en vigueur, vérifié par `scanner-cle-publique.pem` : 5 entrées, les identifiants de S2 (`deb-go-scan.log`),
  aucune hors chi ; son horodatage est relevé, non prédit (un passage quotidien peut avoir remplacé `8c5af298`) ;
- gabarit : noms, alias et sous-composants égaux à ceux du VEX chi de `f5e6bcb0` ; produit
  `pkg:oci/sample-app-deb@sha256:734e2abd…`. Réserve : la base de Grype a changé entre le 24/11 et le 26/11 ; un alias ajouté
  donnerait un écart sur ce cas, qui serait une information sur la base, pas un défaut du binaire ;
- artefact : digest relu `734e2abd…`, un seul fichier `sample-app_1.0.0-3_amd64.deb` de sha256 `7d39e428…`, binaire
  `/usr/bin/sample-app` de sha256 `ce1a6502…` ;
- `go version -m` : go1.26.11, GOOS=linux, un seul module `dep`, `github.com/go-chi/chi/v5@v5.2.3` ;
- témoins présents : `(*Mux).ServeHTTP`, `(*Mux).routeHTTP`, `net/http.(*Server).Serve` ;
- seul le paquet racine `github.com/go-chi/chi/v5` est lié, aucune fonction de `chi/v5/middleware` ;
- fichiers sources de chi : la forme est relevée (avec ou sans `@v5.2.3`), `mux.go` y figure (témoin positif de la même
  forme), et ce sont les 7 de l'image : `chain.go`, `chi.go`, `context.go`, `mux.go`, `path_value.go`, `pattern.go`,
  `tree.go` ;
- 0 chemin sous `middleware/` (les deux formes), 0 `middleware.`, 0 `middleware` hors `[Mm]iddlewares`, 0 `RealIP`,
  `ClientIPFromXFF`, `GetClientIP`, `RedirectSlashes`, 0 `realip` ou `/strip.go`.

**Bilan attendu : 28 cas, 0 écart.** Le gabarit est gardé à côté du journal (`vex-go-binaire-gabarit.json`).

## Suite, prédite après la mesure

- (b) brouillon de la session, non validé : `07a-sbom-grype/vex/sample-app-deb-734e2abd.json`, produit et sous-composants du
  gabarit, `author` et horodatages vides ; chaque `impact_statement` écrit d'après le journal de (a) ;
- (c) verdict de `signer-vex.sh verifier` (copie de `deb-brouillon-verif.sh`) : tel quel refusé, copie témoin acceptée,
  5 énoncés, 5 échéances ;
- fiches OSV (requête vers api.osv.dev) : seulement sur accord du propriétaire ;
- validation du propriétaire, préalables de `piece8-signer.sh`, signature sur accord nommé, scan après le VEX.

## (a), résultat (note de 2026-11-27T09:18:58Z)

[Journal](vex-go-binaire.log), 09:17:57 à 09:17:58 UTC : **28 cas, 0 écart**, conforme. Scan en vigueur du
2026-11-26T23:09:52Z (celui de `scan-go.sh cible`), 5 entrées chi, aucune autre ; alias inchangés depuis le 24/11 (forme du
gabarit `0c222a08dbe1b90c`, égale à celle du VEX de `f5e6bcb0`). Fichiers sources de chi en forme `chi/v5@v5.2.3/x.go`, la même
que l'image, 7 fichiers dont `mux.go`. Constat sans effet sur le VEX : la ligne `dep` de chi n'a pas de somme `h1:` dans ce
binaire (construction depuis le dossier vendor de la fermeture), alors que l'image l'a.

## (b) brouillon de la session, non validé

[`07a-sbom-grype/vex/sample-app-deb-734e2abd.json`](../../07a-sbom-grype/vex/sample-app-deb-734e2abd.json), sha256 `aabc0764a09e4ac7`.
Écrit par programme depuis le gabarit de (a) : noms, alias, produit et sous-composants du gabarit à l'octet près. Justification
et `impact_statement` : ceux du VEX de `f5e6bcb0` (texte validé et signé le 24/11), où seuls changent le début (binaire
`/usr/bin/sample-app` du paquet `sample-app_1.0.0-3_amd64.deb`, fichier sha256 `ce1a65029261632b…`, Go 1.26.11, artefact
`734e2abd…`) et le journal cité (`07d-deb-go126/resultats/vex-go-binaire.log`, 2026-11-27). `@id` du document
`…/vex/sample-app-deb/734e2abd` ; `author` et horodatages vides ; 0 occurrence de `f5e6bcb0`, `56f3cd7d`, `60f25f5c`,
`10d475d0`, `07c-reconstruction`.

## (c) verdict de `verifier`, prédiction

[`vex-go-brouillon-verif.sh`](../vex-go-brouillon-verif.sh), copie de `07c-reconstruction-go/vex-brouillon-verif.sh` (diff en
tête du journal, un cas ajouté), journal `vex-go-brouillon-verif.log` : juge `scan-outil` reconstruit depuis HEAD
(`7dde1a8ed457f254`) ; brouillon tel quel refusé (code 1) ; copie témoin (auteur témoin, heure du moment, jamais signée)
acceptée, exemption de 5 énoncés, 5 échéances à 30 jours ; aucun VEX publié sur `734e2abd` (`PUBLIES|0` dans
`builds/vex/sample-app-deb`, où seul `60f25f5c` en a un) ; `outil/` inchangé. **Bilan attendu : 7 cas, 0 écart.**

## (c), résultat (note de 2026-11-27T09:20:46Z)

[Journal](vex-go-brouillon-verif.log), 09:19:14 à 09:19:24 UTC : **7 cas, 0 écart**, conforme. Brouillon tel quel refusé
(`REFUS|énoncés non classables … 0/5`) ; copie témoin acceptée : exemption de 5 énoncés (0 large), sujet `734e2abd`,
5 échéances à 30 jours ; `PUBLIES|0` dans `builds/vex/sample-app-deb` ; `outil/` inchangé.

**Précision sur la note de (a)** : la ligne `dep` sans somme `h1:` vient de `GOFLAGS := -mod=vendor` de
`packaging/debian/rules` (l. 9), qui construit depuis le `vendor/` de l'archive de sources ; « vendor de la fermeture » était
inexact.

## (d) fiches OSV, prédiction (sur accord du propriétaire)

[`vex-go-osv.sh`](../vex-go-osv.sh), section 5 de `vex-binaire.sh` de la 07c isolée parce qu'elle sort du PoC : 5 GET vers
`https://api.osv.dev/v1/vulns/<id>`, rien d'autre n'est envoyé. Lancement :
`ACCORD='<phrase>' bash poc/bricks/07d-deb-go126/vex-go-osv.sh poc/bricks/07d-deb-go126/resultats/vex-go-osv.log`.
- 5 fiches lues, chacune à son identifiant ; aucun import hors de `github.com/go-chi/chi/v5/middleware` ;
- `GO-2026-5775` et `GO-2026-5777` : import `chi/v5/middleware`, symbole `RealIP` (comme le 24/11) ;
- fiches GHSA sans imports (24/11) : `RealIP` cité par `GHSA-3fxj-6jh8-hvhx`, `ClientIPFromXFF` ou `GetClientIP` par
  `GHSA-j6qf-3m9c-vwj3`, `RedirectSlashes` par `GHSA-mqqf-5wvp-8fh8` (summary ou details). Ces trois cas ne sont pas mesurés
  à ce jour : un « non » dirait que l'énoncé s'appuie sur une autre source que la fiche, à revoir avant validation ;
- dates de modification et alias relevés, non prédits.

**Bilan attendu : 12 cas, 0 écart.**

## (d), résultat (note de 2026-11-27T09:29:39Z)

Accord du propriétaire, verbatim : « J'autorise ». [Journal](vex-go-osv.log), 09:29:18 à 09:29:20 UTC : **12 cas, 0 écart**,
conforme. 5 fiches lues ; imports seulement dans `chi/v5/middleware` (`RealIP`, pour `GO-2026-5775` et `GO-2026-5777`) ;
les trois fiches GHSA citent le symbole de leur énoncé (summary ou details). Dates de modification égales à celles du 24/11
(07c) ; empreintes égales pour les deux fiches GO, différentes pour les trois fiches GHSA (`85d0f8bb`, `1651c936`, `20d10fbf`
contre `f6ffdfd1`, `453db4eb`, `3f7a523f`) sans changement de `modified` : la différence n'est pas lue (les fiches ne sont
pas gardées), les contrôles du brouillon tiennent sur les fiches du jour.

## Sur avis du conseiller : portée du relevé OSV, sources de chi, formulation (note de 2026-11-27T09:33:02Z)

**Correction de la note de (d)** : pour les trois fiches GHSA, le relevé montre seulement que le nom du symbole figure dans la
fiche ; pour `GHSA-j6qf-3m9c-vwj3` et `GHSA-mqqf-5wvp-8fh8`, le seul paquet affecté listé est la racine `chi/v5`, que le binaire
lie. « Les 5 fiches soutiennent les énoncés » disait plus que la mesure.

### (e) sources de chi v5.2.3, prédiction

[`vex-go-sources.sh`](../vex-go-sources.sh), lecture locale sans réseau du paquet racine de chi v5.2.3 vendu dans
`~/.cache/supply-chain-poc/08/s4d-controles/src/vendor` (seule copie locale ; middleware absent), journal
`vex-go-sources.log` :
- `modules.txt` : chi v5.2.3, seul paquet `github.com/go-chi/chi/v5`, dossier `middleware` absent ;
- 9 fichiers `.go` (les 7 du binaire, plus `path_value_fallback.go` et `pattern_fallback.go`) ;
- 0 occurrence de `RealIP`, `RedirectSlashes`, `ClientIPFromXFF`, `GetClientIP` dans ces `.go` ;
- le README du module renvoie `RealIP` et `RedirectSlashes` à `chi/middleware` ;
- 0 fichier du module vendu ne cite `ClientIPFromXFF` ou `GetClientIP`.
Limite : sans les sources de `middleware` (téléchargement), l'existence de `ClientIPFromXFF` et `GetClientIP` en v5.2.3 n'est
pas vérifiée ; leur absence du paquet racine l'est. **Bilan attendu : 11 cas, 0 écart.**

### (b) brouillon, deuxième forme

Formulation corrigée, seul changement : « Le binaire /usr/bin/sample-app du paquet sample-app_1.0.0-3_amd64.deb (fichier
sha256 ce1a65029261632b…, Go 1.26.11) de l'artefact … » devient « Le binaire /usr/bin/sample-app (sha256 ce1a65029261632b…,
Go 1.26.11) du paquet sample-app_1.0.0-3_amd64.deb de l'artefact … » (l'empreinte est celle du binaire, le paquet est
`7d39e428…`). Brouillon sha256 `189a268d5d0b9fc4` (était `aabc0764a09e4ac7`). Le VEX signé de `60f25f5c` garde l'ancienne
forme : on n'y touche pas.

### (c) verdict, deuxième passage, prédiction

`vex-go-brouillon-verif.sh` inchangé, journal `vex-go-brouillon-verif-2.log` : **7 cas, 0 écart**, comme le premier passage.
Les fiches OSV ne sont pas relues (identifiants inchangés ; un second relevé demanderait un nouvel accord).

### (e) et (c) deuxième passage, résultats (note de 2026-11-27T09:33:39Z)

- (e) [journal](vex-go-sources.log), 09:33:14 UTC : **11 cas, 0 écart**, conforme. Le paquet racine de chi v5.2.3 ne
  définit ni ne cite aucun des quatre symboles ; le README range `RealIP` et `RedirectSlashes` sous `chi/middleware`.
- (c) [journal](vex-go-brouillon-verif-2.log), 09:33:14 à 09:33:24 UTC : **7 cas, 0 écart**, conforme, sur le brouillon
  `189a268d5d0b9fc4`.

## Validation du propriétaire et préalables de la signature (note de 2026-11-27T09:34:40Z)

**Validation**, verbatim : « Oui, je valide » (brouillon `189a268d5d0b9fc4` et auteur proposé). Seul champ écrit :
`author` = « Ghislain LE MEUR » ; document sha256 `af31a50b025c0597`. Cette validation ne vaut pas accord de signature.

### (f) préalables, prédiction

`mise exec -- bash poc/bricks/07a-sbom-grype/piece8-signer.sh prealables poc/bricks/07a-sbom-grype/vex/sample-app-deb-734e2abd.json af31a50b025c0597`,
lecture seule, journal `07a-sbom-grype/resultats/piece8-signer-prealables-sample-app-deb-734e2abd.log` : image déduite du
document `builds/sample-app-deb@734e2abd…` ; document à l'empreinte attendue, horodatages vides ; `bao` vérifié ; mots de
passe présents (`test -s`) ; `poc-vex` authentifié sur `/v2/` (200) ; juge `7dde1a8e…` ; redirection vers `openbao-0` ouverte
puis fermée sans connexion ; copie horodatée acceptée par `verifier` ; aucun VEX publié sur `734e2abd`. **Bilan attendu :
10 cas, 0 écart** (comme pour `f5e6bcb0` le 24/11). Ensuite seulement : accord nommé de signature, pour ce document seul.

### (f), résultat (note de 2026-11-27T09:35:27Z)

[Journal](../../07a-sbom-grype/resultats/piece8-signer-prealables-sample-app-deb-734e2abd.log), 09:34:53 à 09:35:04 UTC :
**10 cas, 0 écart**, conforme. Copie horodatée acceptée (exemption de 5 énoncés, 0 large, 5 échéances au
2026-12-27T09:35:03Z) ; aucun VEX publié sur `734e2abd` ; rien signé, document du dépôt inchangé (`af31a50b025c0597`).

### (g) signature, prédiction

`ACCORD='<phrase du propriétaire>' mise exec -- bash poc/bricks/07a-sbom-grype/piece8-signer.sh signer poc/bricks/07a-sbom-grype/vex/sample-app-deb-734e2abd.json af31a50b025c0597`,
journal `07a-sbom-grype/resultats/piece8-signer-signer-sample-app-deb-734e2abd.log` : préalables refaits ; document du dépôt
horodaté (seul champ écrit), seuls les horodatages changent par rapport à HEAD, `verifier` accepte ; connexion userpass
« proprietaire » (politique `vex-signature`, 900 s, mot de passe lu par `bao` dans son fichier) ; signature
`hashivault://vex` et publication par `poc-vex` dans `builds/vex/sample-app-deb`, en referrer de `734e2abd` (le VEX
`44f86e53` de `60f25f5c` y reste) ; révocation de soi, redirection fermée ; relecture `PUBLIES|5`. **Bilan attendu : 15 cas,
0 écart.** Échéance prévue : 30 jours après l'horodatage. Écritures : Zot (un referrer) et le fichier du dépôt (horodatages),
rien d'autre. **En attente de l'accord nommé du propriétaire.**

Ensuite, à préparer à sec : effet du VEX sur un passage du CronJob `scan-sample-app-deb` lancé à la main (pod dans le
cluster : accord à part), attendu `5 écartée(s) par un VEX`.

### (g), résultat (note de 2026-11-27T09:37:34Z)

Accord nommé du propriétaire, verbatim : « J'autorise » (signature et publication de ce document seul).
[Journal](../../07a-sbom-grype/resultats/piece8-signer-signer-sample-app-deb-734e2abd.log), 09:36:26 à 09:36:45 UTC :
**15 cas, 0 écart**, conforme. Document horodaté `2026-11-27T09:36:37Z` (seuls les horodatages ont changé ; sha256
`0eef7d6c…`), accepté ; connexion userpass « proprietaire » (politique `vex-signature`, 900 s) ; signé (`hashivault://vex`,
bundle `77554e9e…`, énoncé signé `839a02a4…`) et **publié `builds/vex/sample-app-deb@sha256:575fe339096d2a3fdeaa004f5d504615f5762d09a6f75bbadb34cd9384ccdf85`,
referrer de `734e2abd`** ; révocation, redirection fermée ; relecture `PUBLIES|5`. Échéance : 2026-12-27T09:36:37Z. Les 5
`AVIS|renouvellement` de la relecture désignent le document lui-même, déjà publié (attendu, comme pour `f5e6bcb0`).

### (h) effet sur un scan, prédiction

[`vex-go-apres-scan.sh`](../vex-go-apres-scan.sh), copie de `07a-sbom-grype/resultats/deb-apres-scan.sh` (diff en tête du
journal), journal `vex-go-apres-scan.log`. **Pod dans le cluster** : Job `scan-sample-app-deb-07d-vex-<heure>` créé depuis le
CronJob `scan/scan-sample-app-deb` (cible `734e2abd`) ; accord du propriétaire à demander.
- Job réussi ; `VEX|1 énoncé(s) vérifié(s), 1 retenu(s), 0 rejeté(s)` (un seul document sur ce digest) ;
- **`SCAN|…sample-app-deb@sha256:734e2abd…, 5 vulnérabilités, 0 KEV, 5 écartée(s) par un VEX`** ; `PUBLIE|` : scan publié ;
- la ligne `SCAN|` du pod visible dans Loki par l'auditeur (Grafana) ;
- tableau de `vex-gabarit.sh` sur le scan neuf : `écartées par un VEX 5`.
**Bilan attendu : 6 cas, 0 écart.**

### (h), résultat (note de 2026-11-27T09:45:12Z)

Accord du propriétaire, verbatim : « J'autorise » (pod du scan manuel). [Journal](vex-go-apres-scan.log), 09:39:10 à
09:44:54 UTC : **6 cas, 0 écart**, conforme. Job `scan-sample-app-deb-07d-vex-093910` réussi (09:39:11Z à 09:44:22Z) ;
`VEX|1 énoncé(s) vérifié(s), 1 retenu(s), 0 rejeté(s)` ; **`SCAN|…734e2abd…, 5 vulnérabilités, 0 KEV, 5 écartée(s) par un
VEX`** ; scan publié `builds/scan/sample-app-deb@sha256:e0f1363a…`, referrer de `734e2abd` ; ligne `SCAN|` visible dans Loki
par l'auditeur ; tableau : 5 écartées, chacune `not_affected (2026-11-27T09:36:37Z)`. Durée du Job : 5 min 11 s, contre
2 min 12 s le 26/11 (cause non mesurée).
