# Verdicts proposés au doc 04 après le relevé J1

**Statut** : verdicts proposés le 02/12/2026. Depuis, le propriétaire a fait inscrire au doc 04 ceux de Pulp (pulpcore, pulp_rpm, pulp_deb) et d'aptly ; pulp_rpm et pulp_deb ont été ajoutés à `projects.tsv`. dnf-plugins-core a suivi (« À surveiller », 02/12/2026), ajouté lui aussi à `projects.tsv`.

- **Accord** : « Lancer J1 », 02/12/2026.
- **Mesures**
  - [`sante-j1.log`](sante-j1.log) (relevé lancé à 2026-12-02T22:03:01Z) ;
  - [`sante-j1-complement.log`](sante-j1-complement.log) (étiquettes triées, à partir de 2026-12-02T22:04:11Z).
- **Fenêtres** : commits depuis le 03/09/2026 (90 jours) ; releases et avis depuis le 02/12/2025 (un an).
- **Script** : [`sante.sh`](../sante.sh).

## Limites de la mesure

- **Ligne « première étiquette listée » du journal** : l'API des étiquettes ne trie pas par date. Cette ligne ne donne donc la dernière étiquette que lorsqu'elle est égale à la dernière release : c'est le cas pour pulpcore, aptly et createrepo_c. Pour dnf-plugins-core et aptly, le complément trie les étiquettes par version.
- **Releases de pulpcore** : le « 100 » est un plafond, car seules les 100 dernières releases ont été lues. Il y en a donc au moins 100 sur un an.
- **Employeurs** : seuls les domaines des adresses sont lus. Les employeurs ne sont pas établis, et une adresse gmail.com ou noreply ne dit rien de l'employeur.
- **SECURITY.md** : le script du relevé confondait l'absence et l'erreur. Le complément de 2026-12-02T22:07:08Z relève donc le code HTTP pour les chemins `SECURITY.md`, `.github/SECURITY.md` et `docs/SECURITY.md` des six dépôts : **404 partout**. Une politique placée dans le dépôt `.github` de l'organisation n'est **pas mesurée** : ce dépôt ne fait pas partie des six de l'accord.
- **Avis de sécurité** : seuls les avis GitHub du dépôt sont comptés. Un processus tenu ailleurs (liste de diffusion, site du projet) n'est pas mesuré.
- **Non mesurés** : les signatures et la provenance des releases (PyPI, images), le délai de correction des CVE et le CLA.
- **Scorecard** : l'API publique répond **HTTP 404** pour pulpcore, pulp_rpm, pulp_deb, createrepo_c et dnf-plugins-core, et HTTP 200 pour aptly (complément, même heure). Le « n/d » est donc une absence d'analyse, pas une erreur. Le CLI demanderait une installation et un jeton : il n'a pas été lancé.
- **Colonnes « stockage » et « non » du tableau Scorecard** : elles sont posées par le script, pas mesurées. Pour createrepo_c, elles s'écartent de `projects.tsv` (chemin critique) et du doc 04, qui le range « chemin critique » à la ligne 137 et « hors chemin critique » à la ligne 134.
- **Lignes des README qui citent rpm ou deb** : un indice de couverture, pas une preuve.

## Grille du doc 04 (§1), dépôt par dépôt

| Dépôt | Release ≤ 6 mois | Commits 90 j | Contributeurs et domaines | Sécurité | Scorecard | Autres constats |
|---|---|---|---|---|---|---|
| pulp/pulpcore | tenu : 3.125.1 du 26/11/2026 ; au moins 100 releases sur un an | 130 | parmi les 10 premiers auteurs humains : redhat.com (6 comptes), gmail.com (3 comptes, dont gerrod3, premier auteur avec 17 commits) ; fusions : pulpbot 35, dralley 22, mdellweg 21, jobselko 13, 4 autres | SECURITY.md absent ; 0 avis GitHub | n/d | GPL-2.0 |
| pulp/pulp_rpm | tenu : 3.39.5 du 28/10/2026 ; 48 releases sur un an | 32 | dralley (redhat.com) 11 commits sur 32 ; **74 fusions sur 100 par dralley**, pulpbot 19, pedro-psb 6, ggainey 1 | SECURITY.md absent ; 0 avis | n/d | les fusions humaines reposent presque sur une personne |
| pulp/pulp_deb | tenu : 3.11.1 du 11/09/2026 ; 9 releases sur un an | 42 | atix.de (quba42, hstct) et noreply ; fusions : quba42 40, hstct 29, jobselko 23, mdellweg 4, dralley 3, ggainey 1 | SECURITY.md absent ; 0 avis | n/d | README : 0 ligne citant rpm, 30 citant deb |
| aptly-dev/aptly | tenu : v1.6.3 du 25/06/2026 ; 1 release sur un an | 104 | neolynx (gmail.com) 43 commits ; **100 fusions sur 100 par neolynx** | SECURITY.md absent ; 0 avis | 3,8 (30/11/2026) | README : 0 ligne citant rpm, 15 citant deb |
| rpm-software-management/createrepo_c | tenu : 1.2.6 du 27/10/2026 | 16 | redhat.com dominant ; fusions réparties sur 9 comptes (kontura 51, ppisar 27) | SECURITY.md absent ; 0 avis | n/d | crée les métadonnées d'un dépôt ; ne télécharge pas |
| rpm-software-management/dnf-plugins-core | **non tenu : dernière release 4.10.1 du 11/03/2025**, même date pour la dernière étiquette numérique ; 0 release sur un an | 4 | fusions réparties sur 11 comptes | SECURITY.md absent ; 0 avis | n/d | fournit `reposync` |

## Lecture selon la règle (proposée)

| Dépôt | Verdict proposé | Raison |
|---|---|---|
| pulpcore | **À surveiller**, inscrit le 02/12/2026 sur décision du propriétaire (pulpcore, pulp_rpm et pulp_deb) | **Critères qui manquent** : SECURITY.md dans le dépôt (404 sur trois chemins) ; Scorecard (404, aucune analyse). **Critères non mesurés** : provenance, délai de correction des CVE, CLA, employeurs, politique au niveau de l'organisation. Le « Sain » de la synthèse du doc 04 (ligne 129) ne repose sur aucune mesure archivée. L'activité, elle, est forte. |
| pulp_rpm | **À surveiller** | Bus factor proche de 1 pour les fusions humaines (dralley). SECURITY.md absent, Scorecard n/d. |
| pulp_deb | **À surveiller** | SECURITY.md absent, Scorecard n/d. Fusions réparties entre ATIX et Red Hat (domaines seulement). |
| aptly | **À surveiller**, confirmé par le propriétaire (« À surveiller », réponse reçue à 2026-12-02T22:22:12Z, inscrit au doc 04 à 2026-12-02T22:22:41Z) | Un seul fusionneur (100 sur 100), une release par an, Scorecard 3,8. À la lettre, « mainteneur unique sans soutien » peut donner Risqué, et son soutien n'est pas établi. Pour libsolv, un cas comparable, le propriétaire a tranché (« À surveiller », 18/11/2026). Description du dépôt : « aptly - Debian repository management tool ». |
| createrepo_c | **À surveiller** (inchangé) | Déjà au doc 04 en « À surveiller, chemin critique » (ligne 137, brique 05, voie 2 de M2), ce qui est cohérent avec [`projects.tsv`](../../../../tools/health/projects.tsv) ; activité tenue. La mention « hors chemin critique » de la ligne 134 (28/10/2026) était périmée : elle est barrée le 02/12/2026. |
| dnf-plugins-core | **Risqué, à la lettre** (aucune release depuis plus de 12 mois) ; **pondéré en « À surveiller, chemin critique » par le propriétaire** (« À surveiller », réponse reçue à 2026-12-02T22:30:52Z, inscrit au doc 04 à 2026-12-02T22:31:04Z) | Il est **déjà exécuté** par la brique 05, close : `python3-dnf-plugins-core` 0:4.3.0-24.el9_7 (paquet de Rocky) figure dans l'image de bootstrap dérivée de mock (lignes de verrou de [`s1.sh`](../../05-rpm-mock/s1.sh), lignes 189-190 et 829 à 845, lecture locale ; sha256 dans [`bootstrap-liste.txt`](../../05-rpm-mock/builders/bootstrap-liste.txt)). Son exécution est établie : mock lance `dnf-3 builddep`, une commande de ce greffon (`dnf-plugins/builddep.py` figure dans le rpm, [`dnfpc-rocky98.log`](dnfpc-rocky98.log)), dans le build hermétique de M3 (que l'appel tourne dans le bootstrap est une déduction tirée de `--installroot`) ([`s1-m3_build1-mock.log`](../../05-rpm-mock/resultats/s1-m3_build1-mock.log), lignes 2723 et 2725). La portée relevée pour dnf 4 le 18/11/2026 ([`m1b-dnf-portee.log`](../../05-rpm-mock/resultats/m1b-dnf-portee.log)) compte déjà ces appels `dnf-3`, mais le verdict « À surveiller » du doc 04 ne nomme que dnf 4, libdnf, librepo et libsolv : le greffon n'y est pas. |

## Conséquences pour la brique 14 (déductions, non mesurées)

- **Côté rpm**
  - Parmi les outils relevés, seul pulp_rpm télécharge et fige un dépôt sans passer par dnf-plugins-core.
  - createrepo_c écrit des métadonnées sans rien télécharger (connaissance de l'outil, non mesurée ici), et `reposync` dépend du verdict de dnf-plugins-core.
- **Côté deb** : pulp_deb et aptly sont actifs. La description d'aptly (« Debian repository management tool ») et son README, qui ne cite jamais rpm, vont dans le sens de l'indice du doc 00 sans le prouver.
- **Pulp** : aucun de ses trois dépôts n'est Risqué. Mais aucun n'a de Scorecard ni de SECURITY.md dans le dépôt : le verdict de synthèse « Sain » ne tient pas sans justification.

## Additif : dnf-plugins-core côté distribution, hors ligne (relevé de 2026-12-02T22:23:30Z)

[Journal](dnfpc-changelog.log), [script](../dnfpc-changelog.sh). Rien n'a été téléchargé. Le paquet lu est déjà dans le cache local de la 05 : `python3-dnf-plugins-core-4.3.0-24.el9_7.noarch.rpm`, de sha256 `3da2880e…` égal à celui de [`bootstrap-liste.txt`](../../05-rpm-mock/builders/bootstrap-liste.txt). C'est donc le paquet de l'image de bootstrap de mock, que la 05 exécute.

- **Construction** : par Rocky (Peridot), le 11/11/2025.
- **Changelog** : 13 entrées en tout ; la plus récente date du 03/10/2025 (4.3.0-24). Le décompte « depuis un an » (0) ne mesure rien : le paquet a été construit avant le début de la fenêtre.
- **Lecture** : la 05 résout contre `vault/rocky/9.7` (D2 (a)), un dépôt figé. Le gel vaut pour tout le bootstrap, pas pour ce seul paquet.
- **Rocky 9.8, hors ligne** (complément de 2026-12-02T22:27:03Z) : le primary de `vault/rocky/9.8/BaseOS`, relevé par la 05 le 18/11/2026 ([`m1b-sources.log`](../../05-rpm-mock/resultats/m1b-sources.log), lignes 24 à 26 : repomd `abac8b17…` signé par la clé de Rocky, primary contrôlé), est encore dans le cache. Son sha256 est égal à l'`open-checksum` du repomd (`aa7c8171…`). Il contient **`dnf-plugins-core` et `python3-dnf-plugins-core` en 4.3.0-26.el9, construits le 16/02/2026**. Rocky reconstruisait donc ce paquet après la 9.7, à l'état du 18/11/2026. Aucune requête réseau ; l'état actuel n'est pas relevé. Mesure archivée par [`dnfpc-rocky98.sh`](../dnfpc-rocky98.sh) ([journal](dnfpc-rocky98.log), 2026-12-02T22:30:01Z) : repomd et primary conformes ; aucun `other.xml` de vault 9.8 dans le cache, donc **contenu des mises à jour 4.3.0-25 et 4.3.0-26 non lu**.

## Additif (2026-12-02T22:30:22Z) : éléments pour le verdict de dnf-plugins-core

- **Décision du propriétaire déjà en jeu** : `python3-dnf-plugins-core` est l'un des six paquets ajoutés par mock dans la décision « Dix lignes » du 17/11/2026 ([README de la 05](../../05-rpm-mock/README.md), ligne 406). Un verdict « Risqué » toucherait cette décision.
- **Condition de retour à « Risqué » écrite pour dnf 4** ([doc 04](../../../../docs/04-sante-projets.md), ligne 139) : dépôt archivé, ou Rocky cesse de reconstruire le paquet. Les deux sont mesurées pour dnf-plugins-core : le dépôt n'est pas archivé (J1, 02/12/2026), et Rocky le reconstruit en 9.8 (état du 18/11/2026, pas d'aujourd'hui).
- **Plan de sortie** : celui de dnf 4 est « non mesuré » ([doc 04](../../../../docs/04-sante-projets.md), ligne 215) et ne nomme pas `builddep`. Étendre le verdict n'en donnerait pas un mesuré.
- **Conséquences (déductions, non mesurées)**
  - « Risqué » : aucun substitut à `builddep` n'est mesuré pour la 05.
  - « À surveiller » : `reposync` resterait possible comme plan de sortie pour rpm dans la 14.
