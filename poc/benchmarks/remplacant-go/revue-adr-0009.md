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

## Témoin N-yarn4, joué pendant la revue

Le tableau du 4 décembre le donne non rejoué : l'outil ne contrôlait alors pas la somme de yarn 4 à la récupération. Le vrai yarn télécharge
depuis le 7 décembre. **Prédiction NY-1**, écrite avant la mesure (`banc/yarn4_somme_fausse.sh`) : une somme de `yarn.lock` changée d'un
caractère fait refuser le projet (code non nul, aucun zip gardé) ; le même projet intact donne le code 0.
