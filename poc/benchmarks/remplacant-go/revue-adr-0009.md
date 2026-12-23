# Revue de l'ADR 0009

Ouverte le 2026-12-23T14:10:48Z, sur le choix du propriétaire (« 1 », revue de l'ADR 0009). Le statut n'est pas changé par ce texte.

## Témoin P-Grype, joué pendant la revue

Le cadrage ([README.md](README.md), section 6) demande que Grype 0.104.1 lise chaque SBOM produit. Nos textes le donnent non joué, « base de
Grype absente du poste ». **C'est faux aujourd'hui** : une base valide, construite le 30 novembre, est dans le banc des fermetures
(`~/.cache/supply-chain-argo-l3/cdx-temoins/grype`). Le témoin se joue donc hors réseau, sans rien télécharger pour Grype.

**Prédictions**, écrites avant la mesure (`banc/grype_sbom.sh`, 15 fermetures) :

| N° | Prédiction |
|---|---|
| PG-1 | Code 0 pour chaque SBOM de closure, en CycloneDX 1.6 et en SPDX 2.3. |
| PG-2 | Les deux formats donnent les mêmes avis (identifiant, paquet, version). |
| PG-3 | Face au SBOM de Hermeto 0.64.0 du même projet, aucun avis de Hermeto ne manque chez closure. |
| PG-4 | lodash 4.17.20 donné en `generic` avec son PURL déclaré (`closure-1.0`) remonte ses avis ; sans PURL, aucun. |
| PG-5 | deb et rpm : le SBOM se lit, mais Grype a besoin de la distribution. Avis attendus avec `--distro` ; sans elle, N. |

**Limite connue d'avance** : la base date du 30 novembre. Le témoin juge la lecture des SBOM, pas l'état des avis du jour.
