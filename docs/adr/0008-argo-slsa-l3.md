# ADR 0008 : Argo Workflows et un attesteur maison pour SLSA Build L3 (plan de bascule)

- **Statut** : **Proposé**. **Piste close le 04/12/2026** par le propriétaire (« Clore la piste ici », heure relevée après la réponse : 15:00:16 UTC) : l'ADR reste « Proposé », la branche `claude/argo-l3` reste à part. Aucune décision d'adoption n'est prise (D1 tranché le 03/12/2026 : évaluation jusqu'au jalon 2, sans adopter) ; rien n'est modifié ailleurs (ni les autres ADR, ni l'index, ni la plateforme en service). **Précision du propriétaire (24/11/2026)** : « on a prouvé que c'était possible, pas qu'on devait encore l'adopter ». Ce plan dit comment faire **si** Argo est retenu ; il ne recommande plus de le retenir.
- **Date** : 2026-11-24 (demandé par le propriétaire : « Plan de bascule »)
- **Décideurs** : propriétaire du projet

## Contexte

Le propriétaire veut réduire l'objectif à SLSA Build L3, remplacer Tekton par Argo Workflows, se passer de Hermeto et si possible de Conforma, et dépendre moins de Red Hat. Le reste (rpm, deb, VEX, licences…) viendra ensuite.

Ce qui est établi ([banc](../../poc/benchmarks/argo/README.md), 24/11/2026) :
- Argo v4.1.6 n'a pas d'équivalent de Chains. Un **attesteur** maison (Go, bibliothèque standard seule) lit les pods, jamais les sorties d'Argo, et signe par OpenBao Transit.
- En kind, les attaques T1a, T1b, T2a, T2b et T3 à T7 sont tenues ; verdict du banc : Go par la règle fixée d'avance. Limites : build trivial, un nœud, une exécution par attaque, ni Kata ni BuildKit.
- La plateforme Tekton a déjà ses 8 tests négatifs tenus (clôture J8, 02/11/2026). La bascule ne crée pas L3 : elle le refait avec un autre moteur.

## L'attesteur comparé à Chains (24/11/2026, avis du conseiller demandé par le propriétaire)

Le banc répond à « est-ce possible ? », pas à « est-ce mieux que Chains ? ». Comparaison entre le code de l'attesteur et celui de Chains v0.29.9 (en service) et v0.30.0 ; relevé : [`chains-releve.log`](../../poc/benchmarks/argo/resultats/chains-releve.log). Aucun des deux n'a été essayé dans les conditions de l'autre.

| Point | Attesteur | Chains | Avantage |
|---|---|---|---|
| Signataire injoignable | Panne : rien de publié, reprise au passage suivant (lu ; OpenBao scellé non joué) | v0.29.9 : marque `signed=true` sans signature (**mesuré**, brique 19, O4). v0.30.0 : n'est plus marqué signé, trois reprises puis `signed=failed`, échec toujours pas compté (lu) | Attesteur contre v0.29.9 ; faible contre v0.30.0 |
| Ce qui est attesté | Les pods exécutés : RuntimeClass, nœud, digest tiré (mesuré en kind, sans RuntimeClass) | L'objet Tekton et ses résultats ; aucune lecture de pod trouvée dans `pkg` et `cmd` (lu) ; la porte juge la RuntimeClass déclarée (mesuré, J6 et J8) | Attesteur |
| Nom du sujet | Configuration | Résultat de la tâche, borné par les tâches signées | Attesteur |
| Publication | Referrer par digest, sans droit `update` (écrit ; concurrence non mesurée) | Tags réécrits en `dsse` : deux envois simultanés, une enveloppe perdue (**mesuré**, 08). v0.30.0 contient le correctif des bundles (#2096, lu) | Attesteur contre v0.29.9 ; à mesurer contre v0.30.0 |
| Taille | 1477 lignes, bibliothèque standard seule | 10 478 lignes, 47 dépendances directes et 439 indirectes ; mais bien plus de formats et de stockages | Attesteur |
| Objet supprimé trop tôt | Aucun finaliseur : supprimé avant jugement, jamais attesté | Finaliseurs sur TaskRun et PipelineRun | **Chains** |
| Pod de construction | Jeton d'exécuteur, sortie vers l'API | Ni jeton, ni sortie | **Tekton et Chains** |
| Preuves | Un banc kind, un build trivial, une exécution par attaque ; deux défauts de sécurité et un refus à tort trouvés en un jour | 8 tests tenus sous Kata (J8, 02/11), rejoués sur RKE2 le 23/11 ([journal](../../poc/bricks/08-trust-plane/resultats/rejeu-un-trait-1.log), dont le seul KO de cette partie porte sur les droits des contrôleurs, pas sur un des 8 tests) | **Chains** |
| Relecture | Un relecteur, plus un vérificateur à écrire (D7) | Communauté. Aucun avis de sécurité publié (relevé le 24/11, avec témoins), ce qui n'est pas un gage : l'échec ouvert d'O4 a été corrigé sans avis | **Chains** |
| Couplage | Forme interne des pods d'Argo, à rejouer à chaque version | Suit Tekton, maintenu par la même communauté | **Chains** |
| Couverture | Une image par exécution | Images, rpm, deb, fermetures, en service | **Chains** |

Le jugement des pods, la règle `argo-resultats` et le jeton lié **compensent une faiblesse d'Argo** (l'exécuteur a un jeton dans le pod) : ce n'est pas un gain sur Chains.

**Avis du conseiller** : pièce contre pièce, l'attesteur est mieux conçu ; système contre système, rien de mesuré ne justifie encore d'adopter.

**Deux faits changent la balance depuis la première version de ce plan :**

1. **Chains v0.30.0** (05/11/2026) contient les deux correctifs attendus, `b1c0af9` (#1834) et #2096, absents de v0.29.9 (comparaison de commits, avec témoin). Lu, non mesuré. La branche de service ne cite pas cette version. Rester sur Tekton vaut donc mieux que ce plan ne le disait.
2. **La puissance d'Argo, premier motif du propriétaire, n'est pas utilisable dans ce montage.** L'attesteur et `Relire` interdisent `outputs`, `inputs`, `when`, `steps`, boucles, `retryStrategy`, `onExit`, `hooks`, `templateRef`, `containerSet`, `sidecars` : il reste un DAG fixe d'un conteneur par étape. Les rouvrir n'a pas le même prix partout (lu, rien d'essayé) : `steps`, boucles fixes, relances et `onExit` sont déterminés par le modèle revu, il faudrait apprendre à l'attesteur à énumérer plus de pods, dont des pods en échec ; `outputs`, `when` sur une sortie et `withParam` font dépendre l'exécution de valeurs que le jeton d'exécuteur peut écrire, et rouvriraient T2b. À l'inverse, la plateforme Tekton n'utilise aujourd'hui ni `when`, ni `finally`, ni `retries`, ni `matrix`, ni `onError`, ni `sidecars` : 9 pipelines et 36 tâches lues ([`fonctions-tekton.log`](../../poc/benchmarks/argo/resultats/fonctions-tekton.log)), et aucune occurrence par recherche de texte dans les YAML et scripts des briques (un seul résultat, du Python), dont les 4 pipelines que l'analyse n'a pas pu lire.

**Défaut trouvé en comparant (lu, à corriger au jalon 1a si le plan continue)** : l'énoncé porte la version d'Argo et celle de l'attesteur, prises dans la configuration **au moment du jugement**, et `Deja` compare l'énoncé octet pour octet. Après une montée de version, un Workflow encore présent recevrait une seconde provenance, qui nommerait une version d'Argo qui ne l'a pas construit. **Corrigé au jalon 1a, passe A (03/12/2026)** : idempotence par invocation, versions observées ; voir le [README du banc](../../poc/benchmarks/argo/README.md).

## Principe : coexister, puis retirer

Espaces, préfixe Zot, compte Zot, clé et rôle OpenBao neufs ; Tekton reste en service et n'est retiré qu'à la fin. Ce n'est **pas** sans effet sur l'existant : voir « Ce que la coexistence modifie ». Deux raisons, mesurées ou lues :
- dans `builds`, la règle `argo-pods` refuserait les pods des TaskRuns, et la règle `zone-build` de la 08 refuse tout jeton projeté ;
- un build reproductible rend **le même digest** que Tekton. Un seul bundle Sigstore v0.3 en referrer d'une image aveugle la porte actuelle : `ec` ne lit plus `.sig` ni `.att` (mesuré, [README de la 10](../../poc/bricks/10-independent-replay/README.md), l. 291). L'attesteur ne doit donc **jamais** écrire sous `builds/**`.

Noms proposés : espaces `argo`, `builds-argo`, `declencheurs-argo`, `attesteur` ; préfixe Zot `argo/**` ; clé Transit `argo-provenance` ; rôle `argo-attesteur`.

## Ce qui remplace quoi

| Rôle | Aujourd'hui | Proposé | Établi |
|---|---|---|---|
| Orchestration | Tekton Pipelines | Argo Workflows, contrôleur seul, sans `argo-server` | kind |
| Provenance | Chains | Attesteur | kind |
| Tâches approuvées | Trusted Resources et `trusted_task` | Digest du modèle dans la liste de l'attesteur, plus pods jugés un à un | kind |
| Déclenchement | EventListener, HMAC, anti-rejeu, rattrapage | Rattrapage seul, adapté (il relit déjà `main` chaque minute) | à écrire ; écrit et testé à sec au jalon 1b (04/12/2026) |
| Admission | Kyverno | Règles natives, ou Kyverno (D3) | 73 cas sur l'API server (natif), au CLI (les deux) |
| Dépendances | Hermeto | `go mod download` natif (D6) | à mesurer ; mesuré à sec au jalon 1b (04/12/2026), Go seul |
| Porte | Conforma | `cosign` et Rego (D7) | hors cluster et kind |
| Horodatage | CronJob qui réémet des bundles | Jeton RFC 3161 dans le bundle de l'attesteur (D10) | à écrire |
| Construction | BuildKit, pod Kata privilégié | Le même, sous Argo | **non mesuré** ; la forme du pod d'Argo sous Kata est mesurée au jalon 2 (04/12/2026), par des sondes et sans BuildKit |
| Replay | Brique 10 | La 10, adaptée (D8) | à écrire |

Conservés tels quels : RKE2, Cilium, Kata, Forgejo, Zot, OpenBao, TSA, Loki et Grafana, Kyverno pour ses autres règles.

## Ce que la coexistence modifie

Le jalon 3 serait la **première écriture de cette branche dans le cluster en service**, celui de l'autre session.

- **Zot** : `zot.json` gagne un préfixe et deux comptes (`poc-argo` pour la publication et, nom proposé au jalon 1c, passe B2, 04/12/2026, lu, `poc-argo-attesteur` pour les bundles), et le service **redémarre**. La rétention (G7) n'efface pas `argo/**` : sa règle `**` a `deleteReferrers` et `deleteUntagged` à faux (lue dans `zot.json`).
- **Objets existants** : liste `zone-confiance` (08), NetworkPolicy d'OpenBao (liste fermée d'espaces), `limites.tsv` et `espaces-sans-politique` (08c). **Corrigé** (jalon 1c, passe B2, 04/12/2026, lu) : `limites.tsv` et `espaces-sans-politique` restent inchangés ; `stockage.sh` (08) gagne les deux comptes Zot.
- **Contrôles de l'autre session** : une cinquantaine de lectures à l'échelle du cluster dans les scripts de la 08 et de la 08c (52 lignes trouvées par recherche, non triées). Un espace neuf peut y faire des écarts : à trier au jalon 1, et jamais pendant R4 ou R5. **Corrigé** (jalon 1c, passe C, 04/12/2026, lu) : le motif des 52 lignes n'est pas retrouvé ; la recherche refaite (`passe-c.py` du banc) cherche dans 59 scripts et trouve 252 lignes dans 28 d'entre eux (231 avant l'additif de C), triées une à une. Aucune ne casse à coup sûr ; neuf décomptes sur une fenêtre de temps peuvent bouger si Argo agit pendant celle-ci, comme l'alerte `KyvernoRefusAnormaux` de la 19, qui tourne sans lanceur ; les suspensions faites avant un redémarrage ne visent que le rattrapage de Tekton.
- **Rejeu de zéro** : il efface tout ce qu'Argo a posé. Argo n'est pas dans `rejeu.sh` ; tant qu'il n'y est pas, c'est cette branche qui le repose.
- **Branche** : celle du service a 21 commits d'avance (relevé du 24/11/2026). La fusionner ici avant de toucher un fichier partagé.

## Conflits avec l'existant, lus et non mesurés

| Existant | Conflit | Traitement proposé |
|---|---|---|
| **Constat Kata** (ADR 0001, l. 142) : une ConfigMap partagée disparaît quand un conteneur se termine ; non reproduit le 03/11, cause inconnue | Un pod Argo a un `init` qui se termine, puis `wait` et `main` qui partagent ses volumes, dont le **jeton projeté** | **Jalon 2, avant tout le reste.** Mesuré le 04/12/2026 (README du banc) : dans 36 pods où `wait` a lu (additif du même jour), le jeton est présent au démarrage de `wait` et après la sortie de `main` ; jamais disparu |
| Pod Security `restricted` par défaut (`08b-rke2/config/pod-security.yaml`) | Le banc était en `baseline`. Les contextes capturés (non root, seccomp, capacités retirées) y répondent à la lecture ; `main` privilégié sous Kata passe par l'exemption existante | Contrôler en dry-run serveur. Jugé au CLI par un intermédiaire au jalon 1c, passe B1 (04/12/2026) : six pods sur sept passent `restricted` ; `construire` n'est admis que par l'exemption `kata`, lue |
| `images-zot-par-digest` (08c) | Images d'Argo venues de quay.io | Copie dans Zot au même digest, signatures revérifiées. Manifestes de service écrits avec les copies et jugés au CLI au jalon 1c, passe B1 (04/12/2026) ; la règle est en `Deny` en service depuis `h5_deny` (06/11/2026) ; copie au jalon 3 |
| `limites-obligatoires` (08c) | `wait` et `main` capturés ont des `resources` vides | `executor.resources` dans la configuration, `resources` dans les modèles, lignes dans `limites.tsv`. Les deux premiers écrits et jugés au CLI au jalon 1c, passe B1 (04/12/2026), règle en `Deny` en service ; **aucune ligne dans `limites.tsv`** (jalon 1c, passe B2, 04/12/2026, lu) : un objet absent arrêterait `h5_limites`, donc tout rejeu de zéro, et les manifestes portent déjà leurs `resources` |
| `zone-build` et `zone-confiance` (08) | Pas de `nodeSelector` ni de tolérance de zone ; espaces neufs hors des listes | Champs dans les modèles ; `argo` et `attesteur` ajoutés à `zone-confiance` ; règle propre pour `builds-argo`. Écrits et jugés au CLI au jalon 1c, passe B1 (04/12/2026) : `declencheurs-argo` ajouté aussi (comme `declencheurs`), règle `zone-build-argo` |
| Cilium (08c) : espaces à liste fermée | `reseau.yaml` du banc (ipBlock) ne se transpose pas : l'API se désigne par `toEntities`. **Corrigé** (jalon 1c, passe B2, 04/12/2026, lu) : l'ipBlock désigne bien un nœud (`policyCIDRMatchMode: nodes` ; la NetworkPolicy `rattrapage` de la 08 joint ainsi l'API) ; seule l'adresse de service de kind ne sert pas | Politiques Cilium écrites pour les quatre espaces au jalon 1c, passe B2, 04/12/2026, lu, non jugé : `toEntities` pour l'API, aucune adresse écrite. Celle de `builds-argo` ouvre aussi le DNS, Zot et Forgejo à `construire` (D5 ; DNS ajouté par l'additif de B2) |
| Identifiant d'écriture de Zot | `argo-pods` et `Relire` refusent tout volume `secret` | Compte `poc-argo` (création par digest dans `argo/**`), Secret admis par son nom dans la seule étape de publication, règle et attesteur adaptés. Attesteur et `Relire` faits au jalon 1a, passe B (04/12/2026) ; règle au jalon 1c |
| Rattrapage « crée s'il manque » | Avec `ttlStrategy` d'un jour, la tête de `main` serait **reconstruite chaque jour** | Pas de TTL sur le Workflow ; purge explicite qui garde la tête et les exécutions non attestées. Rattrapage écrit et testé à sec au jalon 1b (04/12/2026) ; purge non écrite |
| `argo-pods-entree` | Interdit `pods/exec` au contrôleur aussi : arrêt forcé non mesuré | Mesurer ; sinon exempter le contrôleur |
| Brique 10 : `vsa.py`, `verifier_entrees.py`, politique | `builder.id`, `buildType` et les entrées exigées (fermeture, `web/dist`, image de build) sont ceux de Chains | L'attesteur inscrit les entrées épinglées du modèle revu dans `resolvedDependencies` ; la 10 accepte un second `builder.id`. Entrées faites au jalon 1a, passe B (04/12/2026), sauf `construire-image` : la recette est le modèle ; la 10 reste à adapter (jalon 6) |
| Brique 19 : `ChainsEchecSignature`, `ChainsMarqueSansSignature` | Métriques de Chains | Deux alertes depuis Loki : refus ou panne de l'attesteur, et **Workflow réussi sans attestation** |
| Audit | Les refus natifs n'alimentent pas `KyvernoRefusAnormaux` | Ils sont dans l'audit de l'API (règle finale `Metadata`), déjà collecté par la 19b : alerte Loki à écrire |

## Ce qui régresse ou change de nature

1. **« Aucun jeton en zone build »** (docs/02) devient « **aucun jeton utile** » : l'exécuteur en porte un, supposé volé, qui ne peut qu'écrire son propre résultat (T1b, T2a).
2. **Test 6** : le pod de construction garde une sortie vers l'API. L'hermétisme se fait dans la construction (`RUN --network=none`, déjà le cas), plus par la NetworkPolicy du pod.
3. **Racine de confiance maison** : l'attesteur (1477 lignes de Go hors tests) remplace Chains, relu par une communauté. Il faut le relire et le rejouer à chaque version d'Argo.
4. **Kubelet de `sc-build`** : il écrit le statut des pods que lit l'attesteur. Probablement **pas** nouveau : Tekton v1.15.5 tire par défaut ses résultats du message de fin (`results-from: termination-message`, lu au tag), et aucun réglage contraire n'a été trouvé dans les scripts de la 08 et de la 08c. Non relevé dans le cluster.
5. **Administrateur du cluster** : il peut retirer une règle ou modifier un pod terminé. Comme avec Chains. La parade de docs/01 §2.2 est le replay dans un autre domaine : sans la 10 (D8), elle tombe.
6. **Conforma** : la porte ne jugerait plus le scan, la VSA ni l'horodatage tant que D7 ne les reprend pas. Et « au moins une provenance conforme » ne s'obtient pas avec `cosign --policy` (PR12) : il faut un **vérificateur maison**, seconde pièce de confiance à nous après l'attesteur.
7. **Expressivité** : DAG fixe, un conteneur par étape, aucune sortie Argo (voir la comparaison). Une tâche Tekton à plusieurs étapes (jusqu'à trois aujourd'hui) devient plusieurs pods, et le digest passé de `construire` à `publier` par un résultat passe par un fichier du PVC.
8. **Red Hat** : la dépendance ne baisse vraiment qu'au retrait de Tekton (jalon 8), donc après le sort du rpm et du deb (D9).

## Décisions

À trancher **avant** le jalon 1. D2, D3 et D8 n'ont de sens que si D1 = (a) ; leur recommandation est entre parenthèses :

| # | Question | Options |
|---|---|---|
| D1 | Direction | (a) poursuivre **l'évaluation** jusqu'au jalon 2, sans adopter ; (b) repli hybride, **non conçu et non mesuré** : Argo orchestre hors de la chaîne de confiance, Tekton et Chains construisent ; (c) rester sur Tekton, et évaluer Chains v0.30.0. **Pas de recommandation d'adoption** (corrigé le 24/11) : le choix dépend du motif. Red Hat : (a), au prix d'une racine de confiance maison et sans effet avant le jalon 8. Puissance : cela dépend de ce qui manque dans Tekton (question posée au propriétaire). Déjà dans Tekton mais pas utilisé : (c). Structure fixe dans Argo : (a), attesteur étendu. Dépend des sorties d'étapes ou d'`argo-server` : hors de la chaîne de confiance, donc (b). **Tranché le 03/12/2026 (23:14 UTC) par le propriétaire : (a)**, « poursuivre l'évaluation jusqu'au jalon 2, sans adopter ». **Piste close le 04/12/2026** (15:00:16 UTC, relevé après la réponse) : voir la fin de la section du jalon 2. |
| D2 | Où | **(a) coexistence dans le cluster en service** (recommandé : pas assez de mémoire pour un second cluster ; prix : les modifications ci-dessus, et un partage du cluster avec l'autre session) ; (b) rejeu de zéro avec Argo seul. **Tranché le 03/12/2026 (23:27 UTC) par le propriétaire : (a)**, sur recommandation du conseiller, pour l'évaluation seulement. (b) retirerait Tekton du service, donc adopterait ; mémoire remesurée le 03/12 à 23:25:59 UTC : 28 Gio pris par les trois VM en marche, environ 16 Go disponibles sur l'hôte. Aucune écriture autorisée par ce choix : l'essai Kata garde son accord séparé. |
| D3 | Admission | **(a) règles natives pour L3, Kyverno pour le reste** (recommandé : jugées telles quelles par l'API server, sans webhook ; prix : un second mécanisme, des refus à suivre par l'audit) ; (b) tout en Kyverno. **Tranché le 03/12/2026 (23:27 UTC) par le propriétaire : (a)**, sur recommandation du conseiller, pour l'évaluation seulement : seule voie mesurée sur un vrai API server (T4 73 sur 73, T2a 7 refus par la règle, deuxième jalon kind). À vérifier en tête du jalon 1c : la version de Kubernetes du RKE2 en service accepte-t-elle les règles natives du banc, et un contrôleur Kyverno tourne-t-il en service. |
| D8 | Replay (10) | **(a) gardé et adapté** (recommandé : seule parade à l'administrateur) ; (b) en pause |

À trancher **au jalon** qui en dépend :

| # | Jalon | Question | Recommandation |
|---|---|---|---|
| D4 | 5 | Accepter « aucun jeton utile » à la place de « aucun jeton » | Oui, si T1c confirme T1b sous Kata |
| D5 | 5 | Accepter une sortie vers l'API dans le pod de construction | Oui, avec le test 6 reformulé : aucune sortie pendant le `RUN`. Point ouvert (jalon 1c, passe B2, 04/12/2026, lu) : faute d'étiquette d'étape, la politique de `builds-argo` ouvre aussi le DNS, Zot et Forgejo à `construire` (DNS ajouté par l'additif de B2) ; la sélection par étape demande un modèle révisé. Les invariants d'union de l'autre session (`construction.sh`, `sortie-builds.sh`) ne lisent que `builds` : aucun ne le verrait (passe C, additif) |
| D6 | 1b | Dépendances sans Hermeto | `go mod download` dans une étape de préparation, au format que le Dockerfile lit déjà (`GOPROXY=file://…/pkg/mod/cache/download`) : garderait B4 et B5 pour Go. npm reste hors de la chaîne, comme aujourd'hui (ADR 0007). Mesuré au jalon 1b (04/12/2026) : `f5e6bcb0` reconstruite depuis la fermeture native ; lieu du téléchargement sous Argo non tranché. **Reporté le 04/12/2026 (09:30 UTC) par le propriétaire** (« Reporter D6 »), sur la proposition relue par le conseiller : `sample-app-v1` garde la fermeture de Hermeto `74c265e7` ; aucun Workflow de préfetch au jalon 1c |
| D7 | 4 | Quelle provenance juger, et quoi d'autre | Pour commencer, garder `cosign --policy` et son refus par excès (PR12) : sûr, sans pièce maison de plus. Passer à « au moins une provenance conforme » (modèle SLSA, vérificateur maison) seulement si le refus gêne. Scan, VSA et horodatage repris ensuite, un par un |
| D9 | 8 | rpm et deb | Figés sur Tekton jusqu'à un portage décidé à part : 41 fichiers sur 65 (05) et 39 sur 55 (06) citent Tekton |
| D10 | 6 | Horodatage | Au jalon 6, où la 10 l'exige ; SLSA le recommande sans l'imposer. Dans l'attesteur, il demande ASN.1 et CMS : soit un client RFC 3161 à part (`timestamp-cli`, déjà dans l'image d'horodatage), soit la fin de « bibliothèque standard seule » |
| D11 | 3 | Identifiant Zot de la publication | Secret monté par la seule étape de publication ; OIDC de Zot reporté en S1 (08c) |

## Jalons

Chaque jalon a un seuil, un retour arrière et une estimation **proposée**, à confirmer (règle du 2×). Seul repère mesuré : la préparation à sec et les deux passages kind ont pris 1 h 28 min, de `9459f95b` (19:01:03 UTC) à `fce4c0b3` (20:29:05 UTC) ; c'est un temps de session sans attente de décision.

| # | Jalon | Seuil (go) | Retour arrière | Estimation |
|---|---|---|---|---|
| 1a | **À sec, attesteur** : entrées épinglées du modèle dans `resolvedDependencies`, volume `secret` nommé admis, ressources ; modèle `sample-app` | Tests et mutations sans écart ; captures rejouées | Rien n'est posé | 3 h |
| 1b | **À sec, entrées** : fermeture native (D6), rattrapage adapté (sans TTL, nom dérivé du commit) | **Même image que le service** (`f5e6bcb0`) construite sur l'hôte, hors réseau, depuis la fermeture native ; le rattrapage ne reconstruit pas un commit attesté | Rien n'est posé | 3 h |
| 1c | **À sec, pose** : manifestes RKE2, règles, Cilium, tri des contrôles à l'échelle du cluster | Objets jugés au CLI ; liste des écarts attendus chez l'autre session | Rien n'est posé | 3 h |
| 2 | **Essai Kata** (sans Argo), accord séparé, après R4 et R5 de la 07c : un espace propre, sa politique Cilium, un pod dérivé de `captures-b/pods.json`, images déjà dans Zot | `wait` lit le volume projeté après la sortie d'`init`, **10 fois sur 10** ; `emptyDir` partagé conservé ; message de fin de `main` privilégié rendu ; T1c mesuré | Suppression de l'espace (aucune écriture dans Zot) | 2 h |
| 3 | **Pose additive** : espaces, rôles, règles, Cilium, Zot, OpenBao, images copiées | Dry-run serveur sans refus imprévu ; verdict de la porte sur `f5e6bcb0` identique avant et après, en lecture (`preuves.sh` ne vaut qu'après un rejeu de zéro, note de la 07c) ; aucun refus anormal | Suppression des espaces, `zot.json` et listes remis ; clé laissée inerte | 4 h |
| 4 | **`sample-app` par Argo** : préparer, construire sous Kata, publier | **Même digest `f5e6bcb0`**, dans `argo/sample-app` ; attesté ; accepté par le vérificateur ; porte actuelle inchangée | Suspension du rattrapage d'Argo | 4 h |
| 5 | **Attaques sur RKE2** : T1 à T7 sous Kata, les 8 tests transposés, arrêt forcé, alertes | Tous conformes ; alertes déclenchées sur incident simulé | Idem | 4 h |
| 6 | **Replay** (D8) et horodatage (D10) | VSA de l'image d'Argo, 24 h imposées par la politique de la 10 | Sans effet sur le service | 4 h, plus 24 h |
| 7 | **Bascule du déclencheur** de `sample-app` | 20 constructions d'affilée attestées, sur un dépôt Forgejo **d'essai** (un Workflow par commit : 20 commits sur `main` de `sample-app` feraient aussi 20 constructions Tekton) ; puis la tête de `sample-app` ; pas d'attente de calendrier | Rattrapage de Tekton réactivé | 2 h |
| 8 | **Retrait de Tekton** (D9) | Plus rien ne le lit : porte, replay, alertes, KPI, rpm, deb | Réinstallation par `rejeu.sh` | à estimer après D9 |

**Jalon 1a : seuil atteint à sec le 04/12/2026 (08:42 UTC)**, pour l'évaluation seulement (D1 = (a)) ; détail dans le [README du banc](../../poc/benchmarks/argo/README.md), passes A et B. Ce qui est fait :
- idempotence par invocation, et versions observées (attesteur 0.3.0) ;
- entrées épinglées du modèle revu dans `resolvedDependencies`, reconnues par `est_entree` de la 10, sauf `construire-image` ;
- Secret de publication admis par son nom et son `secretName` ;
- modèle `sample-app-v1` jugé sur un banc synthétique ;
- 245 tests, 136 mutations sur 136, captures a et b rejouées.

Restent hors de 1a : la règle `argo-pods` (jalon 1c), la 10 (jalon 6, D8) et toute forme réelle de pod de `sample-app-v1` (jalons 2 à 4).

**Jalon 1b : seuil atteint à sec le 04/12/2026 (09:21 UTC)**, pour l'évaluation seulement ; détail dans le [README du banc](../../poc/benchmarks/argo/README.md). Ce qui est mesuré :
- `go mod download` rend les 6 fichiers Go de la fermeture de Hermeto, octet pour octet ; seul manque `.build-config.json` ;
- `f5e6bcb0` reconstruite deux fois sur l'hôte, par `bench.sh` de la 04 inchangé, avec un démon BuildKit sans réseau (`rootlesskit --net=none`), depuis cette seule fermeture ;
- rattrapage écrit pour Argo (Workflow `sample-app-<commit>`, sans TTL) : il ne recrée pas un Workflow présent, quelle que soit sa phase ; un effacement fait tomber la garantie (témoin) ;
- 42 tests et 26 mutations sur 26 pour le rattrapage ; attesteur inchangé (0.3.0).

`web/dist`, seconde entrée de l'image, reste produit avec Hermeto (npm), comme dans le service : la mesure ne vaut que pour Go. **Reporté le 04/12/2026 (09:30 UTC) par le propriétaire** (« Reporter D6 »), sur la proposition relue par le conseiller : `sample-app-v1` garde la fermeture de Hermeto `74c265e7` ; aucun Workflow de préfetch au jalon 1c. Avant ce report, D6 restait à trancher : la mesure ne dit pas où le téléchargement tournerait sous Argo, et une fermeture native demande un modèle révisé (digest `31553c4f…` au lieu de `74c265e7`). Restent hors de 1b : la purge, le lien entre le nom et le commit dans l'admission, le manifeste du rattrapage (jalon 1c).

**Jalon 1c : seuil atteint à sec, avec réserves, le 04/12/2026** (passes A, B1, B2 et C ; B2 et C lues, non jugées) ; détail dans le [README du banc](../../poc/benchmarks/argo/README.md). Jugé au CLI de Kyverno 1.19.2, en création, sur des pods synthétiques contrôlés par un oracle tiré de `captures-b` :
- règles natives sous les noms du service : 104 cas sur 104, rejoués avec le déployeur de RKE2 (`system:admin`, lu dans l'audit de la 08) et la copie Zot d'`argoexec` ;
- manifestes des quatre espaces, et sept pods (quatre étapes de `sample-app-v1`, contrôleur, attesteur, rattrapage), face aux politiques Kyverno du service : tous admis, et aucun tenu à une zone. Les quatre règles de la 08c y sont en `Deny` depuis `h5_deny` (06/11/2026, rejouée le 01/12), et non en audit comme le dit leur fichier ; `pods-isolation` et les règles de zone l'ont toujours été ;
- deux règles proposées et Pod Security `restricted` par intermédiaire : 51 cas sur 51, puis 54 sur 54 avec trois témoins ajoutés après relecture ; l'exemption `kata` est mesurée par le service dans `builds` (rejeu du 01/12), pas dans `builds-argo`.

Écarts attendus chez l'autre session, à ce stade : la liste de `zone-confiance` ; la règle neuve `zone-build-argo` ; les images d'Argo copiées dans Zot ; la configuration de l'attesteur, qui doit nommer la copie Zot de l'exécuteur (additif du 04/12/2026). Le jalon 1a a jugé `sample-app-v1` sur une forme de `wait` que le contrôleur ne produit pas (montages de `main` recopiés) ; l'attesteur ne lit pas ces montages. Passe B2, lue et non jugée : dans Zot, l'entrée `argo/**` de `zot.json` et deux comptes dans `stockage.sh`, puis un redémarrage ; une entrée de plus dans la NetworkPolicy d'OpenBao ; dans OpenBao, une clé, une politique et un rôle. `limites.tsv`, `espaces-sans-politique` et les politiques d'hôte de Cilium restent inchangés. Réserve sur B1 : le pod de l'attesteur gagnera un identifiant Zot et une CA, non rejugés. Passe C, lue : aucune lecture à l'échelle du cluster des scripts de la 08 et de la 08c ne casse à coup sûr. Neuf décomptes sur une fenêtre de temps (`FailedCreate`, `PolicyViolation`, pods en cours sur sc-build, redémarrages, capture de H6) bougeraient si Argo agissait pendant la fenêtre. L'alerte `KyvernoRefusAnormaux` (19) compte les refus de Kyverno de tout le cluster, sans lanceur : au-delà de cinq refus des règles Kyverno d'Argo en cinq minutes, elle se déclencherait (additif de C). Les suspensions faites avant un redémarrage (`kata.sh`, `durcissement.sh`, `j7.sh` de la 19b) ne visent que le rattrapage de Tekton et les PipelineRun de `builds` : un Workflow d'Argo traverserait le redémarrage. Les huit CRD, les six règles natives et leurs liaisons ne font l'objet d'aucune assertion de ces scripts. Non triés : les lecteurs des autres briques que `rejeu.sh` lance.

**Jalon 2 : seuil atteint sur le cluster en service, avec réserves, le 04/12/2026** ([README du banc](../../poc/benchmarks/argo/README.md), section « Jalon 2 : résultats »). Essai Kata sans Argo dans un espace retiré ensuite :
- **lecture du volume projeté après la sortie d'`init`** : 10 sur 10 aux limites de l'exécuteur de B1, puis 10 sur 10 en confirmation ;
- **`emptyDir` et message de fin de `main` privilégié** : tenus ;
- **T1c** : `main` privilégié monte le partage virtio-fs de l'invité et y retrouve l'`emptyDir`, mais pas le jeton (pod de diagnostic, additif du même jour ; le premier pod n'avait pas de témoin positif).

Une première série a donné 7 sur 10, à des limites de 32Mi : la taille de la VM suit les limites (37 300 kB de mémoire, contre 262 004 kB à 256Mi), et la VM entière y manque de mémoire. Réserves :
- un `StartError` de l'agent Kata dans une VM de 36 Mo, cause probable la mémoire, non établie ;
- la mémoire d'un vrai `init` copiant `argoexec` n'est pas mesurée. **Corrigé** (additif du même jour, trois points mesurés) : la VM reçoit la somme des limites de `wait` et de `main`, sans celle d'`init`, moins 60 à 66 Mio. C'est une hypothèse compatible avec ces trois points, non établie. Écart pour le jalon 3 : une étape et un exécuteur à petites limites donnent une VM trop petite ;
- les sondes imitent la forme d'Argo, pas son code.

D1 = (a) est ainsi épuisé : l'évaluation va jusqu'au jalon 2, sans adoption. Faisable n'est pas adopté.

**Piste close le 04/12/2026** par le propriétaire, choix « Clore la piste ici » (heure relevée après la réponse : 15:00:16 UTC). Quatre options lui étaient données : clore, étendre l'évaluation au jalon 3, le repli hybride (b), revenir au remplaçant de Hermeto. Effets :
- l'ADR reste « Proposé » et la branche `claude/argo-l3` reste à part. Rien n'est adopté, et rien de cette piste n'est resté dans le cluster en service : l'espace du jalon 2 est retiré ;
- aucun jalon suivant n'est prévu. Le plan ci-dessus reste le mode d'emploi si la piste est rouverte, avec deux préalables du jalon 3 non faits : l'audit de santé d'Argo au doc 04 et l'écart de taille de la VM vu au jalon 2 ;
- D1 (c) s'y range. Chains v0.30.0 a été évalué au banc les 25 et 26/11 (`poc/bricks/08-trust-plane/essais/chains-v0300*`, sur la branche principale). Restent l'adaptation de la porte au renommage `pipelineTask/<nom>`, puis la montée de version en service, sur accord.

**Arrêt.** Jalon 2 en échec sur le volume projeté : un seul essai de plus, le mode sans `init` d'Argo (bêta, désactivé par défaut), qui change la forme des pods donc l'attesteur et les règles. S'il échoue aussi : repli hybride. Jalon 4 sans le même digest : arrêt et diagnostic avant le jalon 5.

## Correspondance avec les 8 tests de docs/01

| Test | Sous Argo | État |
|---|---|---|
| 1 Jeton ou clé OpenBao | T1b, T5 | kind |
| 2 Spec en ligne | T4 | kind |
| 3 Statut modifié | T3 ; l'attesteur ignore les sorties | kind |
| 4 Privilégié hors Kata, `hostPath` | T4, et règles de la 08 | kind, hors Kata |
| 5 Webhook non signé ou rejoué | Plus de webhook : seul le déclencheur crée (T4), nom dérivé du commit | kind pour la création ; rattrapage à écrire ; écrit et testé à sec au jalon 1b (04/12/2026) |
| 6 Sortie réseau | À reformuler (D5) | non joué |
| 7 Artefact non signé | Signature exigée à part (`cosign/sign/v1`) | hors cluster (PR3) |
| 8 Horodatage | Au jalon 6 (D10) | à écrire |

## Conséquences, et plan de sortie

- **Santé d'Argo** : à auditer au doc 04 avant le jalon 3 (relevé du banc : Scorecard 7,4, images signées vérifiées, 14 avis en 2026, un mainteneur principal). L'attesteur est un composant interne : il y entre avec sa propre ligne.
- **Plan de sortie** : jusqu'au jalon 7, arrêter Argo n'affecte pas le service. Après le jalon 8, la sortie est le repli hybride, donc garder les scripts Tekton dans l'historique et dans `rejeu.sh` jusqu'à une décision contraire.
- **Suivi d'Argo** : à chaque version, rejouer les captures (forme des pods et de la spec figée) et les 73 cas d'admission. Trois contournements de Strict en 2026 : ne jamais s'y fier seul.
- **Modèle de menace** (docs/01) : à compléter si le plan est adopté (jeton d'exécuteur, kubelet de la zone build, administrateur, attesteur).
- **Ce plan ne couvre pas** : rpm, deb, OpenPGP, licences, VEX, KPI, l'interface web, le multi-projets. Ils restent sur l'existant.
