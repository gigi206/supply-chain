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
