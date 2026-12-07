# Brique 16, Debian 12 : grille du verdict de bookworm au doc 04

Écrite le 07/12/2026, à partir de 11:16:10Z (`date -u`), après le relevé S1-S4 ([résultats](d12-sante-predictions.md), journaux [`reseau`](d12-sante-reseau.log) et [`lecture`](d12-sante-lecture-passage1.log) (passage 1)). Lecture locale seulement. La recommandation « À surveiller, chemin critique » a été validée par le conseiller (relecture après `1c12096f`) ; cette grille, écrite ensuite selon ses retouches, n'est pas relue.

**Statut** : question 1 répondue, « À surveiller (Reco.) », verbatim, réponse reçue à 2026-12-07T11:17:33Z (question posée à 11:16:47Z) ; inscrit au doc 04 (§3, ligne 153 ; plan de sortie au §6, ligne 227) à 2026-12-07T11:18:05Z.

nodejs 18 viendra dans un second envoi : sa question dépend de celle-ci, et elle porte aussi le prix de `-security`.

## bookworm : grille du doc 04 (§1), à la lettre

Critères lus dans le doc 04, lignes 9 à 16. Une distribution n'est pas un dépôt de code : plusieurs critères ne s'y appliquent pas tels quels.

| Critère | Mesure | Lecture |
|---|---|---|
| Release ≤ 6 mois | 12.15, `InRelease` de `main` daté du 11/07/2026 : 149 jours au 07/12/2026 | tenu, si une version ponctuelle compte comme release |
| Commits sur 90 jours | sans objet ; à la place, 1 174 paquets binaires de `bookworm-security` plus récents que `main`, sans date par paquet ; `InRelease` de `-security` daté du 06/12/2026 | corrections publiées après le 11/07/2026 : **tenu par analogie** |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | non mesuré ; « par qui » (équipe de sécurité ou équipe LTS) non mesuré | **non établi** |
| Processus de sécurité | `eol` (support régulier) **dépassé** le 2026-07-11 ; `eol-lts` le 2028-06-30 ; dates lues dans `distro-info-data 0.58+deb12u7` de `main`, figé au 11/07/2026 | **support régulier terminé** ; LTS déclaré, non mesuré au-delà de `-security` |
| Releases signées avec provenance | `main` et `-security` signés, vérifiés par les clés de la graine ; pas de provenance au sens SLSA | signatures tenues ; provenance sans objet |
| Scorecard ≥ 6 | hors GitHub | **non établi** (n/a) |
| Délai de correction des CVE | non mesuré | — |
| Maturité | version stable, 12 | sans objet |

## bookworm : règle « Risqué »

| Cas « Risqué » (doc 04, §1) | Au 07/12/2026 | Plus tard |
|---|---|---|
| Aucune release depuis plus de 12 mois | non : 149 jours depuis la 12.15 | **à la lettre, oui le 11/07/2027** si aucune version ponctuelle ne suit |
| Projet archivé | non | `eol-lts` atteint le 2028-06-30 |
| Mainteneur unique sans soutien | non (distribution) | — |
| Compromission non résolue | non recherchée | — |

**Ce qui compte comme release** (proposé, à valider avec le verdict) : une version ponctuelle **ou** une publication signée de `bookworm-security` qui porte des paquets plus récents que ceux du relevé précédent. Sinon, bookworm basculerait le 11/07/2027 alors que Debian le corrige encore.

## Réserve : le build ne consomme pas les corrections

- Le verdict s'appuierait sur des corrections que le build ne consomme pas.
  - `main` est figé au 11/07/2026, et le chroot bookworm (141 paquets, L1) n'en sort pas.
  - Aucune chaîne deb ne lit `-security` (`prefetch-deb`, ligne 53).
  - Dnf 4 avait été admis sur un paquet corrigé et réellement exécuté ; ici, ce n'est pas le cas.
- Combien des 141 paquets ont une version plus récente dans `-security` : **18**, mesuré après la question par le second passage de la lecture ([journal](d12-sante-lecture.log), 11:19:04Z).

## Plan de sortie et retour à « Risqué » (proposés)

- **Plan de sortie** (doc 04, §6) : retirer la cible Debian 12 de la matrice. trixie reste, dans les 06 et 07d. Rien d'autre ne dépend de bookworm.
- **Retour à « Risqué »**, testable au ré-audit trimestriel :
  - `eol-lts` est atteint ;
  - ou `-security` ne porte rien de plus récent qu'au relevé précédent ;
  - ou une révision de `distro-info-data` avance `eol-lts`.

## Question 1 : verdict de bookworm au doc 04

| Option | Effet |
|---|---|
| **À surveiller (Reco.)** | « À surveiller, chemin critique », par précédent de dnf 4 : support régulier terminé, LTS jusqu'au 2028-06-30. Inscription : la réserve (corrections non consommées), la définition de la release, le plan de sortie et le retour à « Risqué » ci-dessus |
| Sans entrée | Comme trixie aujourd'hui : aucune entrée pour la distribution, §1 ligne 24 (processus de sécurité de la distro). Le support régulier terminé n'est alors écrit nulle part au doc 04 |
| Sain | Les critères non établis (contributeurs, Scorecard) et le support régulier terminé sont admis |
| Risqué | Interdit : la cible Debian 12 est à revoir (plan de sortie appliqué) |

## Question 2 : le chroot bookworm lit-il `bookworm-security` ? (préparée à sec, 07/12/2026)

**Statut** : répondue, « Ajouter -security (Reco.) », verbatim, réponse reçue à 2026-12-07T11:24:47Z (question posée à 11:24:34Z) ; additif au doc 04 (lignes 153 et 227) à 2026-12-07T11:25:09Z. Mise en œuvre à faire : L1 refaite hors réseau sur deux miroirs, puis les copies bookworm (T).

Posée seule, avant le verdict de nodejs 18, dont le texte en dépend. Relecture du conseiller après `a7413c44` : forme en deux envois, recommandation « Ajouter » validée **sous condition** que les lectures ci-dessous ne demandent ni la porte, ni un changement de politique, ni une tâche trixie. Ces lectures ne sont pas relues.

**Constat** :
- Sans `-security`, le chroot reste à l'état du 11/07/2026, quel que soit l'instantané choisi.
- 18 des 141 paquets du chroot ont une correction dans `-security`, dont `libssl3`, `zlib1g`, `xz-utils`, `perl` et `apt`.
- Ces paquets font partie de l'environnement de build. Leur entrée dans le produit n'est pas mesurée.

**Lectures du prix** (dépôt seulement) :

| Point | Lu | Effet |
|---|---|---|
| `Valid-Until` | `-security` en porte un (13/12/2026), `main` non. Le motif des 06 et 07d est `deb [check-valid-until=no] …` ([`construire-builder.signee.yaml`](../../06-deb-sbuild/builder/construire-builder.signee.yaml), lignes 97 et 98) ; `prefetch-deb` télécharge par sha256, sans lire `Valid-Until` | un instantané épinglé reste utilisable après le 13/12 |
| Porte | `porte.rego` juge les fermetures par nom de tâche et nom de résultat (lignes 123, 124, 186, 187) ; le résultat `INSTANTANE_ARTIFACT_INPUTS` n'y est pas lu | aucune retouche de la porte (lu, non mesuré) |
| Politique de sortie (08c) | `prefetch-deb-sortie.yaml` : port 80 vers les adresses publiques, sans règle de chemin (`l7Proxy: false`) ; même hôte | aucun changement de politique (lu dans le dépôt, état en service non relu) |
| Portée | seules les copies bookworm, ni écrites ni signées (T), changent ; aucune tâche trixie | trixie intact |
| Liste L1 | l'index de `-security` est vérifié et gardé sous `16/sante/sec` | L1 refaite hors réseau, sans nouveau GET |

**Ce que coûte « Ajouter »** :
- Les copies bookworm cessent d'être de simples changements de suite. Dans `prefetch-deb` :
  - un second instantané `http://snapshot.debian.org/archive/debian-security/…` (contrôle de la ligne 53 élargi) ;
  - un second sha256 d'`InRelease` ;
  - des chemins `pool/updates/main/` (contrôle de la ligne 82 élargi) ;
  - un second résultat d'instantané.
- `construire-deb` et le chroot de `construire-builder` reçoivent deux sources.
- Les pipelines reçoivent deux paramètres de plus.
- L1 est à refaire sur deux miroirs ; la liste de 141 paquets change.
- **Asymétrie** : trixie ne lit toujours pas `trixie-security`, une limite déjà écrite dans la 06.

| Option | Effet |
|---|---|
| **Ajouter `-security` (Reco.)** | Le chroot et le build de bookworm prennent les corrections. Prix ci-dessus ; L1 refaite hors réseau avant T. La réserve du verdict de bookworm est levée pour le chroot ; les dépendances de build sont jugées à L2 |
| Garder la réserve | État accepté au verdict de bookworm, comme pour trixie : les copies restent des changements de suite, le build prend `main` au 11/07/2026 (18 paquets du chroot sans leurs corrections) |

## Question 3 : verdict de nodejs 18 au doc 04 (préparée à sec, 07/12/2026)

**Statut** : répondue, « À surveiller (Reco.) », verbatim, réponse reçue à 2026-12-07T11:32:27Z (question posée à 11:27:57Z) ; inscrit au doc 04 en additif aux lignes 153 et 227 à 2026-12-07T11:32:47Z.

Second envoi, après la réponse à la question 2. Recommandation validée par le conseiller (relecture après `aec9040f`), retouches de texte faites ensuite, non relues. nodejs est une dépendance de build du deb (`Build-Depends: debhelper-compat (= 13), nodejs`), pas un paquet du chroot.

| Critère ou cas | Mesure | Lecture |
|---|---|---|
| Amont : release ≤ 6 mois, et cas « Risqué » à plus de 12 mois | dernière 18.x : v18.20.8 du 2025-03-27, soit 620 jours au 07/12/2026 ; le projet Node.js publie encore (20.x du 2026-03-24) (`index.json`, non signé) | **remplit le critère « Risqué » lu par ligne de version** (la ligne 18.x) ; le projet, lui, publie. dnf 4 était un dépôt entier sans release. La fin de vie déclarée par l'amont n'est pas mesurée |
| Distribution : support | nodejs absent de `security-support-limited` et de `security-support-ended.deb12` (`debian-security-support` du 30/06/2026, donc d'avant `eol`) | aucune restriction déclarée à cette date |
| Distribution : corrections | `18.20.4+dfsg-1~deb12u3` dans `-security`, contre `deb12u2` dans `main`, sans date | **une** correction, sans date (dnf 4 : trois mesurées en 12 mois) ; le build devrait la prendre une fois `-security` mis en œuvre (question 2), **à mesurer en L2** |
| Contributeurs, Scorecard, délai des CVE | non mesurés pour le paquet Debian | **non établi** |

**Pondération** : précédent de dnf 4 (ligne 140). La ligne 18.x de l'amont est sans release depuis plus de 12 mois, mais la distribution la reconstruit et l'a corrigée au moins une fois depuis `main`.

**Retour à « Risqué »**, testable au ré-audit :
- nodejs ou libnode108 entre dans une liste de support restreint ou de fin de support pour deb12. Ces listes ne peuvent plus changer que par `-security` : si `-security` ne porte pas de `debian-security-support` plus récent, le ré-audit écrit « liste du 30/06/2026, non relue », pas « absent » ;
- ou `eol-lts` de bookworm est atteint.

**Plan de sortie** (proposé) :
- retirer la cible Debian 12 de la matrice (même plan que bookworm) ;
- ou installer dans le chroot un Node amont d'une ligne maintenue, comme Go amont. C'est un nouveau choix, ni évalué ni proposé ici.

| Option | Effet |
|---|---|
| **À surveiller (Reco.)** | « À surveiller, chemin critique », par précédent de dnf 4 ; on inscrit le retour à « Risqué » et le plan de sortie ci-dessus. Réserve tant que `-security` n'est pas mis en œuvre : le build prendrait `deb12u2` |
| Sans entrée | Comme le nodejs de trixie aujourd'hui : aucune entrée (§1, ligne 24) ; la ligne 18.x sans release depuis 620 jours n'est alors écrite nulle part |
| Risqué | Interdit : bookworm ne se construit plus sans changer la source de nodejs (Node amont, à évaluer) ou sans retirer la cible |
