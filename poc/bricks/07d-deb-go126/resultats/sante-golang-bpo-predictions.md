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
