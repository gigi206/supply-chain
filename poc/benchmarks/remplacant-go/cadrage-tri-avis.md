# Tri des avis de l'image de prefetch de closure

Écrit le 2026-12-23T23:00:29Z, **avant le téléchargement de la base et tout scan**. Accord du propriétaire : « Trier les avis (Reco.) » : l'image peut être signée une fois chaque avis examiné avec une base
Grype du jour ; openssl est mis à jour dès que le canal le permet. L'accord couvre le téléchargement de la base et le tri sur l'hôte. **La signature sera demandée à part.**

- **Objet** : l'archive OCI publiée, `sha256:92150d07…`, digest contrôlé avant le scan. Ni cluster, ni Zot, ni VEX signé, ni changement de closure ou de l'image.
- **Banc** : [banc/tri_avis.sh](banc/tri_avis.sh). La base du jour (241 Mo, construite le 2026-12-23T06:20:21Z) va dans un dossier neuf ; celle du 30/11 n'est pas touchée.
- **Critère du projet** : la porte ne refuse qu'une faille exploitée connue (KEV) sans VEX valide (`poc/bricks/07a-sbom-grype/politique/porte/scan.rego`:135). Un avis « High » ne bloque pas par lui-même.
- **Le tri n'est pas un VEX** : l'ADR 0004 réserve `not_affected` au propriétaire, sur preuve, et note qu'aucun outil d'atteignabilité n'est évalué. Je sépare donc ce qui est prouvé de ce qui est jugé.

## Classes, fixées avant la mesure

| Classe | Sens | Preuve exigée |
|---|---|---|
| **A** | Corrigé par nixpkgs, Grype ne lit que la version | le correctif, lu dans son contenu et relié à l'avis |
| **B** | Code absent de l'image | binaire, symbole ou paquet absent, relevé dans l'image |
| **C** | Code présent, hors du chemin de closure pour gomod et npm : **jugé, non prouvé**, reste ouvert | le chemin nommé, et ce qui manque pour le prouver |
| **D** | Atteint, ou atteinte non écartée | rapporté au propriétaire |

Un avis sur la bibliothèque standard de Go 1.27.5 ou sur un module lié dans `closure` toucherait le binaire, donc un rejeu complet : il serait rapporté, pas corrigé ici.

## Prédictions

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| TA-1 | sha256 de la base égal à `latest.json` ; grype 0.104.1 la dit `valid` malgré le schéma v6.1.11 | un écart, un refus |
| TA-2 | Ancienne base sur l'archive : 62 avis, comme sur le dossier de construction | un autre compte |
| TA-3 | Base du jour : plus de 62 avis ; aucun KEV ; 2 critiques, les mêmes | un KEV, un critique neuf |
| TA-4 | openssl : 15 avis, les mêmes que la page d'OpenSSL ; témoins CVE-2026-120666 et CVE-2026-84785 présents. Confiance moyenne : les deux avis du 22/12 peuvent manquer | un autre compte |
| TA-5 | Aucun avis sur la bibliothèque standard de Go 1.27.5 ni sur un module lié dans `closure` | un avis |
| TA-6 | Tous les avis de modules Go viennent des `go.mod` des sources de Go, aucun d'un binaire | un avis tiré d'un binaire |
| TA-7 | libssh2 : les dix avis en classe A, un correctif lu pour chacun | un avis sans correctif |
