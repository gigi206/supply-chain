# Santé de golang-1.26 dans trixie-backports, prédictions (2026-11-26T14:06:15Z)

Étape de la carte « verdict docs/04 de trixie-backports », préparée et lancée sans accord nommé : lectures publiques et
anonymes, comme le relevé de lintian de la 06. Aucun téléchargement de paquet, rien d'installé. Un passage.

Script : [sante-golang-bpo.sh](../sante-golang-bpo.sh). Le paquet amont (Go) n'est pas jugé ici : seul l'est son
empaquetage Debian dans backports, qui décide des correctifs reçus par le deb.

| N° | Mesure | Prédiction |
|---|---|---|
| G1 | sources.debian.org | `1.26.11-1~bpo13+1` listée, suite `trixie-backports` |
| G2 | changelog de cette version | au moins 6 entrées sur 365 jours (une par version mineure de Go 1.26) ; signataires surtout `@debian.org` |
| G3 | `debian/control` | Maintainer : une équipe (liste de diffusion), au moins 2 Uploaders ; domaines non tranchés |
| G4 | security-tracker | page présente, entrées CVE > 0 ; hypothèse non tranchée : `trixie-backports` n'y est pas suivie |
| G5 | backports.debian.org | au moins une phrase sur la sécurité ; hypothèse : suivi « au mieux » par les mainteneurs, sans l'équipe de sécurité |

## Critère du verdict proposé (règles du doc 04, §1)

- **Risqué** si aucune entrée en 12 mois, ou un seul signataire sans équipe : alors la voie backports est écartée.
- **À surveiller** si G2 et G3 tiennent mais que G4 ou G5 confirment un suivi de sécurité hors de l'équipe de sécurité :
  plan de sortie à écrire (retour à `golang-1.24` de trixie, avec `GO-2026-6859` en réserve, ou Go amont).
- **Sain** seulement si le suivi de sécurité de backports est établi comme celui de trixie (non attendu).

Le verdict est proposé au propriétaire ; il n'est pas inscrit au doc 04 sans sa réponse.

## Résultat (note de 2026-11-26T14:06:51Z)

Passage unique : [journal](sante-golang-bpo.log), 14:06:20Z, dépôt `b7964111`, 0 KO, code 0.

| N° | Mesuré |
|---|---|
| G1 | tenu : `1.26.11-1~bpo13+1` dans `trixie-backports` |
| G2 | tenu : 21 entrées sur 365 jours, 11 sur 183 ; signataires tous `@debian.org` (domaine d'identité Debian, qui ne dit rien de l'employeur). L'entrée de backports est du 13/11/2026, 3 jours après `1.26.11-1` dans unstable (10/11) |
| G3 | tenu : Maintainer une équipe (adresse `@tracker.debian.org`), 6 adresses `@debian.org` entre Maintainer et Uploaders (compte brut du bloc) |
| G4 | tenu, hypothèse confirmée sur cette page : 66 CVE listées ; suites nommées : forky et sid seulement, **trixie-backports n'y est pas suivie** |
| G5 | tenu (32 phrases), **hypothèse non tranchée** : la page publie des avis de sécurité de backports (« BSA ») pour d'autres paquets ; aucune ligne lue ne dit qui assure ce suivi ni n'en nomme un pour golang |

**Fait le plus utile, lu dans la liste des versions (G1)** : backports n'a reçu que **3 versions de Go 1.26** (1.26.5,
1.26.8, 1.26.11) contre au moins 12 dans sid (1.26.2 à 1.26.11, liste limitée à 15 lignes). Les correctifs de Go arrivent
donc dans backports par paliers, pas à chaque version mineure.

Verdict proposé selon le critère écrit avant : **À surveiller** (activité et équipe tenues ; suivi de sécurité de
backports non établi comme celui de trixie, cadence par paliers). Plan de sortie à écrire avec le verdict : revenir à
`golang-1.24` de trixie (et à `GO-2026-6859` en réserve), ou compiler avec Go amont comme la voie image (07c). Proposé au
propriétaire, pas inscrit au doc 04.

Heures : 14:05:00Z à 14:06:51Z (script, prédictions, passage, note).

## Retouche après relecture du conseiller (note de 2026-11-26T14:10:06Z)

- **« 3 versions sur au moins 12 » n'est pas établi** : la liste de sources.debian.org n'est pas un historique (le changelog
  nomme 1.26.9-1, 1.26.8-1 et 1.26.8-2 dans unstable, absentes de la liste, tronquée à 15 lignes), et elle compte des
  révisions Debian, pas des versions de Go. L'historique complet est mesuré à part :
  [prédictions](historique-golang-predictions.md). Le verdict proposé attend ce résultat.
- **Signataires** : le critère « un seul signataire » n'était pas jugeable sur les domaines. Compté hors ligne dans le
  changelog en cache (adresses distinctes, sans les noms) : **2 sur 183 jours, 3 sur 365 jours**. Pas « un seul », mais
  un petit nombre.
- **Contrôles faits hors ligne** : aucun des 158 paquets restants du verrou ne dépend d'un paquet Go dans l'index de trixie
  à `20261121T080000Z` ; `porte.rego` ne lit pas l'URI de l'instantané (seul `porte_test.rego` la cite, en donnée de test,
  avec `20261104T000000Z`) ; `rejeu-entrees.sh` épingle l'InRelease par digest.
