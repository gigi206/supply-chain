# Go amont : santé, reproductibilité, et signataires de golang-1.24, prédictions (2026-11-26T14:34:05Z)

**Décision du propriétaire** sur « Quelle source de Go pour le deb ? » : « Relevé et chiffrage de Go amont d'abord,
décision ensuite » (verbatim, **transmise par une session forkée** de cette conversation, non tapée ici). Ce n'est
accord pour aucune écriture : pas de verdict au doc 04 ni de correctif de `debian/` avant la décision. Corrections reçues
avec elle, à ne pas reprendre comme des faits : « pas d'équipe de sécurité pour backports » (G5 non tranché) ; Go amont
« reproductible, avec une équipe de sécurité » (non lu).

Constat de départ : **Go amont n'a aucun verdict au doc 04** (ni dans `tools/health/projects.tsv`), alors que la voie
image le compile depuis la 07c (toolchain `go1.26.11` vérifiée par go.dev et sum.golang.org).

Script : [sante-go-amont.sh](../sante-go-amont.sh), lectures publiques et anonymes, un passage, aucun binaire téléchargé.

| N° | Mesure | Prédiction |
|---|---|---|
| U1 | release la plus récente | ≤ 6 mois (go1.26.11 en novembre 2026) ; plusieurs versions mineures de 2026 annoncées avec des correctifs de sécurité |
| U2 | commits de golang/go sur 90 jours | au moins 1000 (plafond du relevé atteint) |
| U3 | domaines des adresses | `google.com` et `golang.org` en tête ; au moins 2 employeurs : **non tranché** (le domaine n'est pas l'employeur) |
| U4 | processus de sécurité | page de politique présente (go.dev/doc/security/policy) ; SECURITY.md : non tranché |
| U5 | signature des archives | sha256 publiés par go.dev ; `.asc` : non tranché |
| U6 | reproductibilité | source lue : billet go.dev/blog/rebuild, qui nomme gorebuild ; rapport go.dev/rebuild présent : non tranché |
| U7 | Scorecard | score présent ; valeur non tranchée |
| C1 | golang-1.24 de Debian | moins d'entrées visant trixie que backports n'en a pour 1.26 ; CVE marquées « no-dsa » ou « postponed » présentes (relevé de la 07c : « no DSA ») |

Critère : chaque ligne est un relevé ; aucune ne tranche seule. La comparaison et le chiffrage de Go amont dans la chaîne
deb (fermeture de sbuild, `Static-Built-Using`, `.buildinfo`, rejeu) sont écrits ensuite, par lecture du dépôt, puis la
décision est posée au propriétaire.
