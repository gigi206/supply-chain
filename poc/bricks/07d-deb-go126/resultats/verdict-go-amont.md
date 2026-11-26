# Verdict proposé pour Go amont au doc 04 (2026-11-26T15:39:54Z)

Condition 3 de la direction Go amont. **Proposé, non inscrit** : rien n'est écrit au doc 04 ni dans `projects.tsv` avant
la réponse du propriétaire. Go amont est sur le chemin critique (compilateur de l'image depuis la 07c, et du deb si la voie
(a) est retenue).

## Grille du doc 04 (§1), case par case

| Critère | Mesure | Source |
|---|---|---|
| release ≤ 6 mois | tenu : go1.26.11 le 2026-11-10, go1.27.4 le même jour | [sante-go-amont.log](sante-go-amont.log), additif U1 |
| commits sur 90 jours | tenu : au moins 1000, 123 auteurs | idem |
| ≥ 3 contributeurs, ≥ 2 employeurs | domaines seulement : google.com 384, golang.org 285, gmail.com 170, loongson.cn 31, amazon.com 26 ; **employeurs non lus** (`golang.org` n'est pas un employeur) | idem |
| processus de sécurité | tenu : SECURITY.md, politique publiée | idem |
| releases signées avec provenance | **signature vérifiée** (sous-clé de la clé Linux de Google, même hôte que l'archive) ; **aucune provenance** (in-toto, SLSA) ; reconstruction publiée par l'équipe Go (gorebuild, ✅ pour linux-amd64), indépendance non établie | [asc-cle.log](asc-cle.log), [sante-go-amont.log](sante-go-amont.log) |
| délai de correction des CVE | **non mesuré** (22 versions mineures sur 28 en 2026 annoncent des correctifs de sécurité : un compte, pas un délai) | additif U1 |
| CLA et éditeur unique | **CLA exigé** (« Step 1 : Sign and submit a CLA ») ; éditeur unique : Google ; licence BSD-3-Clause | [sante-go-cla.log](sante-go-cla.log) |
| Scorecard ≥ 6 | tenu : 6,2 (23/11/2026). Contrôles : Code-Review 10, Maintained 10, Security-Policy 10, Fuzzing 10, License 10, Pinned-Dependencies 4, Binary-Artifacts 0, SAST 0, CII-Best-Practices 0, Signed-Releases -1 ; **pas de contrôle Vulnerabilities** dans la réponse | [sante-go-amont.log](sante-go-amont.log), cache |

## Lecture selon la règle

Deux critères manquent ou sont signalés : la **provenance** (signature seule) et le **CLA avec éditeur unique**. La règle
dit : « un critère manque » → À surveiller. Précédent du doc 04 : une catégorie « **Sain, mais un seul éditeur** » existe
(Grafana, Loki : un seul éditeur, Loki sans signature ni attestation).

Options :
- **À surveiller, chemin critique** (règle) : plan de sortie obligatoire. Plan mesuré : backports, voie (ii) à
  `20261121T080000Z` ; il **vieillit** : tout Go arrivé dans backports après le 21/11 tombe sur trixie 13.8 (17 lignes du
  verrou changées, I7).
- **Sain, mais un seul éditeur** (précédent de Grafana et Loki) : signature vérifiée, activité et Scorecard tenus ; le CLA
  et l'absence de provenance sont notés.

## Décision (note de 2026-11-26T15:42:18Z)

Décision du propriétaire « À surveiller », verbatim, sur la question « Quel verdict pour Go amont au doc 04 ? ». Inscrit au doc 04 (§3, ligne « À surveiller, chemin critique, ajouté le 26/11/2026 », et
tableau des plans de sortie) et dans `tools/health/projects.tsv` (« Go (toolchain) », chemin critique). Le plan de sortie
de l'image n'est pas mesuré : noté tel quel.
