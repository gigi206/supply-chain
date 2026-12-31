# Ubuntu 24.04 : bilan de la cible et question de clôture (à sec, 28/12/2026)

**Cible CLOSE avec réserves le 29/12/2026** : « 1 » du propriétaire à 2026-12-29T06:34:01Z, à la question « Est-ce que je clos la cible Ubuntu 24.04 avec ces réserves, par un commit local et sans rien pousser (1), ou pas encore (2) ? ». Les treize réserves ci-dessous sont acceptées telles quelles. La brique 16 reste ouverte.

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

**Rejeu**
1. **Délai de 24 h levé** pour ce deb (« Fait le tout de suite », 2026-12-28T22:51:27Z) : le rejeu ne dit rien d'un contenu qui dépendrait du jour de construction. Il a eu lieu 2 h 30 après le build, le même jour. Le propriétaire a décidé la levée, mais n'avait pas lu le texte exact de la dérogation avant la signature ; la VSA publiée cite ce texte (`ed0632c1`).
2. **Trousseau d'Ubuntu apporté par l'hôte** dans `sc-replay` : indépendance un peu moindre que pour Debian 12.
3. **Domaine de rejeu séparé techniquement, pas organisationnellement** : même propriétaire, même hôte (réserve de la 10, déjà acceptée).
4. **La VSA porte `POC_REPLAY_BIT_IDENTIQUE`**, pas `SLSA_BUILD_LEVEL_3` (décision du 12/11).

**Scan et suivi**

5. **Scan planifié non observé** : seul un Job lancé à la main est mesuré. La porte refuse un scan de plus de 7 jours : par calcul, ce deb serait refusé à partir du 04/01/2027 vers 21:51Z sans nouveau scan. *Note du 31/12/2026* : le propriétaire a choisi de laisser expirer ce scan (« 1 », 2026-12-31T10:21:50Z). Un CronJob à 15:00 UTC a été posé le 28/12 selon le journal de l'étape ; ni sa présence depuis, ni un passage planifié n'ont été relus.
6. **Ni série de fraîcheur, ni alerte** pour ce scan, comme pour Debian 12 ; le deb noble est aussi hors des produits suivis par la 20 (KPI).
7. **VEX** : échéance le 31/12 vers 20:09Z. Selon l'autre session, non relu ici, les accès OpenBao recréés sur l'hôte ne sont plus ceux du cluster : pas de re-signature en l'état. Sans effet sur la porte tant qu'aucun KEV n'est trouvé. Toute la plateforme est concernée.

**Construction et porte**

8. **Go et Node viennent de l'amont**, hors de l'archive Ubuntu (Go l'était déjà pour Debian 12) : leurs correctifs se suivent à la main.
9. **Poches `noble` et `noble-security` seulement** : les corrections de `noble-updates` ne sont pas consommées (choix du 10/12).
10. **La porte ne distingue pas la distribution** : une tâche noble listée vaut une tâche trixie (limite du dessin, comme pour Debian 12).
11. **Deux références posées sans effet mesuré** : `preparer-builder` (`a4ec4cde…`) et `construire-builder` (`6802c974…`). La porte n'a jamais jugé l'image de build, seulement le deb.
12. **Pic du tmpfs sous-estimé** dans le journal de `construire-builder` : 1 677 Mo affichés, 1 771 Mo relevés entre les étapes. Réserve acceptée le 25/12 ; l'arrêt en route est corrigé depuis, la sous-estimation reste. Sans effet sur l'image.

**Journaux**

13. **Session A du rejeu non relue dans Grafana** : le cluster était éteint. Les lectures anonymes de Zot sont dans son journal d'audit, leur collecte n'est pas vérifiée. Les journaux de `sc-replay` ne vont pas dans Grafana (reporté, déjà inscrit pour la 10) ; ceux des scripts sont dans `resultats/`.

**Levée** : le doute sur l'audit de l'API relevé dans Q (filtre Grafana), relu le 28/12.

## Ce que la clôture ne ferait pas

Elle ne clôt pas la brique 16 : AlmaLinux 9 et CentOS Stream 10 restent à faire. La borne de temps n'était levée que jusqu'à la fin d'Ubuntu ; toute cible rpm demande donc une nouvelle décision, posée à part. Elle ne pousse rien.

## Question

« Est-ce que je clos la cible Ubuntu 24.04 avec ces réserves ? »

## Relecture

Le conseiller a relu ce bilan après `3c1a3b5b` : réserves incomplètes. La liste ci-dessus est complétée depuis, d'après les fichiers `u24-*` ; cette version n'est **pas relue**. Recommandation validée : clore avec réserves.
