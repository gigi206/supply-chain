# Ubuntu 24.04 : bilan de la cible et question de clôture (à sec, 28/12/2026)

## Ce qui est tenu

| Étape | Résultat | Preuve |
|---|---|---|
| Image de build (racine Debian 13, chroot noble, Go et Node amont) | `sbuild-ubuntu2404@c04cb4ae…`, signée et horodatée | [B](u24-r13-b-predictions.md) |
| Fermeture | 152 paquets, `b150110f…` | [P](u24-p-predictions.md) |
| Deb | `9a39e898…` ; identique dans quatre constructions : banc, pipeline, répétition, reconstruction lien coupé | [D](u24-d2-predictions.md), [RV](u24-rv-dessin.md) |
| Porte | quatre références `16-u24` inscrites et posées | [Q](u24-q-predictions.md) |
| Signes et scan | dépôt apt signé, accepté par l'apt de noble ; 11 vulnérabilités, 0 KEV | [S](u24-s-predictions.md) |
| Rejeu indépendant | `PASSED`, VSA `f3176114…` publiée (`3fd2bcec…`) | [RV](u24-rv-dessin.md) |
| **Verdict** | **la porte admet le deb noble, 0 violation** (Job `porte-16-rv-noble-231753`) | [journal](u24-rv-porte-porte.log) |

## Réserves proposées

1. **Délai de 24 h levé** pour ce deb (« Fait le tout de suite », 2026-12-28T22:51:27Z) : le rejeu ne dit rien d'un contenu qui dépendrait du jour de construction. Il a eu lieu 2 h 30 après le build, le même jour.
2. **Trousseau d'Ubuntu apporté par l'hôte** dans `sc-replay` : indépendance un peu moindre que pour Debian 12.
3. **Domaine de rejeu séparé techniquement, pas organisationnellement** : même propriétaire, même hôte (réserve de la 10, déjà acceptée).
4. **Scan planifié jamais observé** : le CronJob de 15:00 UTC n'a eu aucun passage, les VM étant éteintes. Sans nouveau scan, la porte refusera ce deb à partir du 04/01/2027 (7 jours).
5. **VEX** : leur échéance est le 31/12, et les accès OpenBao de l'hôte ne correspondent plus au cluster. Sans effet sur la porte tant qu'aucun KEV n'est trouvé. Ce point touche toute la plateforme, pas seulement Ubuntu.
6. **Go hors de l'archive Ubuntu** : Go et Node viennent de l'amont, comme Go pour Debian 12. Leurs correctifs se suivent à la main.
7. **SLSA** : la VSA porte `POC_REPLAY_BIT_IDENTIQUE`, pas `SLSA_BUILD_LEVEL_3` (décision du 12/11).

## Ce que la clôture ne ferait pas

Elle ne clôt pas la brique 16 : AlmaLinux 9 et CentOS Stream 10 restent à faire. La borne de temps n'était levée que jusqu'à la fin d'Ubuntu ; toute cible rpm demande donc une nouvelle décision, posée à part. Elle ne pousse rien.

## Question

« Est-ce que je clos la cible Ubuntu 24.04 avec ces réserves ? »
