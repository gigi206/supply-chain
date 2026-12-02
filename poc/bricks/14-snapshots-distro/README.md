# Brique 14 : snapshots-distro (cadrage)

Seuil (README racine, brique 14) : rebuild offline depuis un snapshot ; ADR 0002. Estimation : 2 pw (règle des 2× : 4 pw).

## Ouverture

Ouverte le 02/12/2026 (2026-12-02T21:59:27Z) sur « Brique 14 (snapshots) », verbatim, réponse du propriétaire à la question « Par quelle brique de 2c commence-t-on ? ». Cette réponse choisit la brique. Elle ne choisit ni l'outil (Pulp ou aptly : objet de l'[ADR 0002](../../../docs/adr/README.md)), ni une installation, ni un téléchargement, ni `pulp_go`. Chaque action suivante soumise à accord fera l'objet d'une question à part.

Le temps passé est relevé dans [`chrono.tsv`](resultats/chrono.tsv), pour que la règle des 2× puisse être jugée. La réponse du propriétaire est arrivée à 2026-12-02T21:56:01Z (heure du message dans le journal de la session, tronquée à la seconde) : la lecture de J0 a commencé là, avant la première ligne du chrono.

## Correction

En proposant cette brique, la session a écrit que Pulp est « Sain » au doc 04. C'est le verdict de synthèse ([doc 04](../../../docs/04-sante-projets.md), ligne 129). Mais la ligne du relevé (ligne 58) est vide : Scorecard « n/d », aucune colonne mesurée. Le [doc 00](../../../docs/00-etude-existant.md), §18, range ce score parmi les points non vérifiés. **Un relevé de santé est donc un préalable à toute installation.**

## Existant (lu, non mesuré ici)

- **05** (rpm) : la fermeture compte 235 fichiers, dont 222 rpm, pour 319 086 430 octets. Elle est poussée dans Zot. Deux builds `--hermetic-build` tournent sans réseau depuis la fermeture restaurée (M3). La source de résolution est `vault/rocky/9.7`, en `baseurl` fixes (D2 (a)) : un dépôt figé, mais sans durée de conservation garantie d'après le doc 00. L'outillage vient de Rocky 9.8 par digest (D4 (a)) ([README de la 05](../05-rpm-mock/README.md)).
- **06** (deb, Debian 13) : la résolution se fait contre l'instantané `snapshot.debian.org` `20261105T000000Z`, puis seule la fermeture compte ([README de la 06](../06-deb-sbuild/README.md)).
- **07d** : la chaîne deb en service (Go amont) garde le seul instantané `20261105T000000Z`. L'instantané de trixie-backports `20261121T080000Z` est le plan de sortie mesuré, pas la voie en service ([doc 04](../../../docs/04-sante-projets.md), ligne 219 ; [README de la 07d](../07d-deb-go126/README.md)).
- **Doc 00, §11**
  - Les snapshots publics servent **en secours seulement**.
  - Les vaults Rocky et Alma n'ont **pas de durée de conservation garantie**.
  - Pour CentOS Stream, un snapshot local est **obligatoire**.
  - En mode `on_demand`, un snapshot Pulp n'est pas une archive.

Le rebuild sans réseau depuis une fermeture est donc déjà mesuré. Ce qui manque : une **source de résolution locale et figée** dans la zone Stockage, à la place des sources publiques.

## Contraintes (lues)

- **Emplacement**
  - L'[ADR 0001](../../../docs/adr/0001-runtime-isolation.md), accepté le 02/12/2026, place les services de stockage en services systemd durcis sur `sc-stockage`, depuis les binaires vérifiés de `mise.toml`.
  - La forme d'installation de Pulp n'est pas relevée. Si elle sort de ce cadre, son emplacement touche un ADR accepté : c'est une décision du propriétaire.
- **Capacité**
  - `sc-stockage` : 2 vCPU, 6 Gi de mémoire ([définition libvirt](../08-trust-plane/libvirt/sc-stockage.xml)), 30 Go de disque ([`vm.sh`](../08-trust-plane/vm.sh), ligne 25 ; « Agrandir maintenant », 20/11/2026).
  - Hôte : mémoire totale 61,3 Gi, disponible 21,3 Gi ; disque `/` : 46 Gi libres (lu dans `/proc/meminfo` et par `statvfs`, 2026-12-02T21:59:27Z).
  - La taille d'un instantané local n'est pas connue. Un miroir partiel (les paquets des fermetures) et un miroir complet ne pèsent pas pareil.
- **Couverture**
  - Le doc 00 décrit aptly comme « Snapshots deb simples ». La session en déduit qu'il ne gère pas les dépôts rpm, sans l'avoir vérifié (à confirmer en J1). Si c'est le cas, l'alternative « Pulp ou aptly » n'a pas de repli pour rpm.
  - Côté rpm, la session n'a cherché que deux outils au doc 04, sans le balayer en entier :
    - createrepo_c, « À surveiller, chemin critique » (ligne 137), cohérent avec [`projects.tsv`](../../../tools/health/projects.tsv) ; la mention « hors chemin critique » de la ligne 134 (28/10) était périmée ; elle est barrée le 02/12/2026 (correction du cadrage, qui plaçait l'écart avec `projects.tsv`) ;
    - dnf 4, « À surveiller » par décision du 18/11/2026.
  - Le greffon `reposync` n'a pas de verdict propre.

## Jalons proposés (chacun soumis à accord)

| Jalon | Contenu | Accord requis pour |
|---|---|---|
| J0 | Ce cadrage, à sec | (fait) |
| J1 | Relevé de santé de pulpcore, pulp_rpm, pulp_deb, aptly, createrepo_c et dnf-plugins-core, sur le modèle de `releve_depot` de la [05](../05-rpm-mock/sante.sh) et de [`scorecard.sh`](../../../tools/health/scorecard.sh) ; hôtes joints : `api.github.com` et `api.securityscorecards.dev` | requêtes externes |
| J2 | Choix de l'outil, de sa forme d'installation, de son emplacement, de la lecture mesurable du seuil et du sort de `pulp_go` | décision du propriétaire |
| J3 | Instantané local, d'abord partiel (paquets des fermetures de la 05 et de la 06) | téléchargements, installation |
| J4 | Résolution contre l'instantané local sans sortie Internet, avec témoin négatif, puis rebuild | pods et Jobs du cluster |
| J5 | ADR 0002 rédigé, à accepter | acceptation par le propriétaire |

**`pulp_go`, à trancher en J2** : l'exigence du propriétaire du 30/10/2026 ([doc 00](../../../docs/00-etude-existant.md), §11) dit que si Pulp est retenu, les plugins manquants sont écrits, comme `pulp_go`. La session en déduit que les 2 pw de l'estimation ne comptent pas ce travail, sans l'avoir vérifié. Brancher un GOPROXY toucherait aussi le prefetch Go, hors de cette brique.

**Lecture du seuil proposée pour J2, à trancher** : la résolution se fait contre l'instantané local, sans sortie Internet. Un témoin montre qu'elle échoue sans cet instantané. Le build qui suit donne les mêmes empreintes que celui de la brique d'origine.

## J1 : relevé de santé (note de 2026-12-02T22:05:20Z, retouchée à 2026-12-02T22:07:54Z après relecture du conseiller)

Lancé sur « Lancer J1 », verbatim, réponse du propriétaire à « Lance-t-on le relevé de santé J1 (requêtes vers GitHub et Scorecard) ? ». [Journal](resultats/sante-j1.log) et [complément](resultats/sante-j1-complement.log) ; aucune installation ni aucun téléchargement hors des réponses d'API. [Grille et verdicts proposés](resultats/verdict-j1.md), **non inscrits au doc 04** avant la décision du propriétaire.

- **Pulp** : pulpcore, pulp_rpm et pulp_deb sont actifs (releases du 26/11, du 28/10 et du 11/09/2026). Aucun n'a de Scorecard (API : HTTP 404) ni de SECURITY.md dans le dépôt (HTTP 404 sur trois chemins ; la politique éventuelle de l'organisation n'est pas mesurée). Pour pulp_rpm, 74 fusions sur 100 viennent d'une seule personne. Verdict proposé : **À surveiller** pour les trois.
- **aptly** : une release en un an, 100 fusions sur 100 par une seule personne, Scorecard 3,8 ; il se décrit comme un outil de dépôts Debian, et aucune ligne de son README ne cite rpm. Verdict **à trancher** : À surveiller (actuel) ou Risqué (« mainteneur unique sans soutien », à la lettre).
- **dnf-plugins-core** (`reposync`) : la dernière release date du 11/03/2025. C'est donc **Risqué à la lettre**. Or il est **déjà exécuté par la 05**, close : `python3-dnf-plugins-core` 4.3.0-24.el9_7 de Rocky est dans l'image de bootstrap dérivée de mock, et mock lance `dnf-3 builddep`. Le verdict de dnf 4 (18/11/2026) ne le nomme pas. Côté distribution, hors ligne : Rocky 9.8 le reconstruit en 4.3.0-26.el9 (16/02/2026), d'après le primary vérifié par la 05 le 18/11 ([grille](resultats/verdict-j1.md), additif). Question à part.

**Verdict de Pulp inscrit** (2026-12-02T22:11:06Z) : « À surveiller », verbatim, réponse reçue à 2026-12-02T22:10:44Z à la question « Quel verdict inscrit-on au doc 04 pour pulpcore, pulp_rpm et pulp_deb ? ». Inscrit au [doc 04](../../../docs/04-sante-projets.md) (Pulp retiré de « Sain », nouvelle ligne datée) ; pulp_rpm et pulp_deb ajoutés à [`projects.tsv`](../../../tools/health/projects.tsv). Reste proposé, non inscrit : dnf-plugins-core (question à part).

**Verdict d'aptly confirmé** (2026-12-02T22:22:41Z) : « À surveiller », verbatim, réponse reçue à 2026-12-02T22:22:12Z à la question « Quel verdict inscrit-on au doc 04 pour aptly ? ». Mention d'aptly au doc 04 complétée (mesures de J1, bus factor de 1, soutien non mesuré).

**Verdict de dnf-plugins-core inscrit** (2026-12-02T22:31:04Z) : « À surveiller », verbatim, réponse reçue à 2026-12-02T22:30:52Z à la question « Quel verdict inscrit-on au doc 04 pour dnf-plugins-core ? ». Nouvelle ligne datée au doc 04 (Risqué à la lettre, pondéré comme dnf 4, même condition de retour) ; ajouté à la ligne de dnf 4 du tableau des plans de sortie (plan non mesuré) et à `projects.tsv`. Le relevé réseau chez Rocky, d'abord annoncé, n'a pas été lancé : le primary vérifié par la 05 y répondait hors ligne.
