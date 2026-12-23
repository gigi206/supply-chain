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
