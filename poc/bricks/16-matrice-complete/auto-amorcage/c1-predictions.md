# Auto-amorçage, C1 : prédictions de la copie de la graine sous `plateforme/graines/sbuild-debian13`

Écrites et commitées **avant** la question d'accord, à sec (hôte et dépôt seuls : aucune requête, ni Zot, ni pod, ni VM, ni clé). Début de C1 : « continue » du propriétaire, 2026-12-05T22:07:45Z (heure lue dans le journal de la session). Emplacement choisi : réponse 3 du cadrage, « Dépôt à part (Reco.) », 2026-12-05T22:01:11Z ([`c-cadrage.md`](c-cadrage.md)).

## Ce que C1 fait

La graine `sbuild-debian13@627a3614`, gardée par G1 dans le cache de l'hôte (disposition OCI `~/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13`, [`g1-graine.log`](g1-graine.log)), est copiée dans le vrai Zot sous `plateforme/graines/sbuild-debian13`, avec ses deux objets de cosign :

1. l'image, **par digest, sans étiquette** (forme de `miroir()`, `08-trust-plane/commun.sh`, ligne 63) ;
2. l'objet `.sig` (`c940f809`, 626 octets) et l'objet `.att` (`dd970e4b`, 795 octets), **par leur étiquette** `sha256-<digest>.sig` et `.att`, comme G1 les a copiés (`g1-graine.sh`, ligne 159). G1 a lu 0 referrer : pas de `-r`.

Compte : `poc-ecriture`, le seul qui écrive hors de `builds/` (`08-trust-plane/stockage/zot.json`, motif `**`). Le fichier d'authentification est fait par `auth_zot` de `08-trust-plane/commun.sh`, en 0600, sous un dossier 0700 du cache de la 16, et effacé à la sortie, même en échec (`find … -delete`). Il ne sert qu'aux trois `oras cp`. Toutes les relectures sont **anonymes**. cosign est confiné comme en G1 : `DOCKER_CONFIG` vide, `TUF_ROOT` neuf, mandataire mort (`127.0.0.1:9`) sauf pour l'adresse de Zot.

Valeurs lues dans les fichiers, jamais recopiées : adresse de Zot (`commun.sh`), digest de la graine (E6 du rejeu du 01/12, comme G1), couches et objets (manifeste et `index.json` de la disposition), clé publique de Chains (`08-trust-plane/resultats/chains-cle-publique.pem`).

## Lectures faites pour ces prédictions (hôte et dépôt seuls)

- **Droits** : `poc-ecriture` a `read`, `create` et `update` sur `**`, **pas `delete`**. Aucun autre compte n'écrit sous `plateforme/`. Lu après la relecture du conseiller (après `525b4b93`) : `zot.json` n'a ni `adminPolicy`, ni `defaultPolicy`, ni groupe, et aucune politique de dépôt ne donne `delete` à un compte.
- **Rétention** : le motif `**` a `deleteUntagged: false` et `deleteReferrers: false`. L'image sans étiquette reste servie, comme l'actuelle sous `builds/builders`. `dedupe: true`, `gc: true`.
- **Extensions de Zot** : `metrics` seule. Zot ne scanne rien lui-même.
- **Scans** : les CronJob de scan visent des images fixes (`07d-deb-go126/scan-planifie.sh` : cible `17cc214b`). Aucun ne parcourt le catalogue.
- **Brique 20** : `releve-zot.sh` ne fait que lister les dépôts hors de `builds/` (`HORS|`, ligne 53). Il n'est lancé qu'à la main (aucun timer ne le cite). `recalcul.py` ne se sert du catalogue qu'à la ligne 227, pour des dépôts de `builds/` nommés. Par lecture, aucune valeur du seuil de la 20 ne change. Un relevé archivé, comparé au suivant, montrerait **une ligne `HORS|` de plus** et un dépôt de plus au catalogue.
- **Admission** (pour C2, prédite ici) : dans l'espace `builds`, s'appliquent `images-zot-par-digest` (`08c/politiques/kyverno/durcissement.yaml`, ligne 56 : préfixe `sc-stockage.poc.test:5000/` et digest), `limites-obligatoires` (08c), `pods-isolation`, `zone-build` et `tekton-references` (`08-trust-plane/politique/admission.yaml`). Dans le dépôt, la politique de signatures posée en permanence, `horodatage-livraison`, est bornée à l'espace `livraison` (`kyverno-permanent.sh`, lignes 8 et 45). Celles du contrôle 9 de `politique.sh` visent `192.168.161.13:5000/*` (`commun.sh`, ligne 82), alors que les pods tirent par `sc-stockage.poc.test:5000`. Aucune règle lue ne borne le dépôt : `plateforme/graines` passe **par lecture**. L'état du cluster n'est pas relu ici : C1-15 le mesure.
- **Alertes** (`19-observabilite/config/regles/alertes.yml`) : aucune ne porte sur les écritures de Zot ou sur `audit-zot`. `KpiSignatureRefusee` vient de l'exportateur de la 20, qui ne lit que trois produits nommés (`20-kpi/exportateur-zot.sh`, ligne 29). `KyvernoRefusAnormaux` demande plus de 5 refus en 5 min : un dry-run admis n'en compte aucun. Par lecture, C1 ne déclenche aucune alerte.
- **Audit** : les écritures de Zot entrent dans Loki sous `{noeud="sc-stockage", source="audit-zot"}` (témoin J6 de la 19b : `journalisation.sh`, lignes 515 à 520, poussée par `poc-ecriture`). Lecture par Grafana, compte auditeur, comptes seulement (forme de `loki()` de [`v-banc.sh`](v-banc.sh), ligne 54).
- **Disque** : `disque_utilise_ratio{point=…}` de sc-stockage, écrit chaque minute (`19b-journalisation/systemd/disque-metriques.sh`), lisible par Grafana (source `prometheus`, forme de `20-kpi/alertes-verif.sh`, ligne 18). Alerte à 0,8 (`DisqueStockagePlein`).
- **Déduplication à l'envoi** : non tranchée par lecture. Depuis une disposition OCI, oras ne monte pas les blobs d'un autre dépôt. Il demande à Zot si chaque blob existe **dans le dépôt cible**. Je n'ai pas lu dans le code de Zot si, avec `dedupe`, cette question reçoit « oui » pour un blob déjà présent dans un autre dépôt. L'envoi va donc de presque rien à environ 985 Mo. Il est mesuré (lignes `Exists` et `Uploaded` de la sortie d'oras, durée), sans écart dans un sens ou dans l'autre.

## Prédictions

**Avant la copie** (un KO arrête tout, rien n'est écrit) :

| N° | Mesure | Prédit | Confiance |
|---|---|---|---|
| C1-1 | Disposition de G1 revérifiée hors réseau (`verifier` de `g1-graine.sh`, valeurs attendues) | 11 blobs, 0 sha256 différent du nom, 3 entrées complètes, 2 couches `999a0ae4` et `afb00709` | haute |
| C1-2 | État de départ, anonyme | `plateforme/graines/sbuild-debian13` absent (`NAME_UNKNOWN`). Reprise après coupure : tout état où chaque objet trouvé est l'un des trois attendus (sous-ensemble ou dépôt vide compris) est accepté, et la copie reprend. Tout objet étranger (autre étiquette, autre digest) arrête | haute |
| C1-3 | Témoins relevés avant : nombre de dépôts au catalogue (N) ; étiquettes de `builds/builders/sbuild-debian13` et leurs digests | relevés, comparés après | — |
| C1-4 | `disque_utilise_ratio` de sc-stockage avant (`/` et `/var/lib`), par Grafana | inférieur à 0,75 ; sinon arrêt avant la copie | haute |

**Copie** (`poc-ecriture`) :

| N° | Mesure | Prédit | Confiance |
|---|---|---|---|
| C1-5 | `oras cp --from-oci-layout <disposition>@sha256:<graine>` vers `plateforme/graines/sbuild-debian13@sha256:<graine>` | code 0 | haute |
| C1-6 | Envoi des blobs (sortie d'oras : `Exists` ou `Uploaded` pour la config et les deux couches), durée | relevé, sans écart ; durée inférieure à 10 min | moyenne (durée) |
| C1-7 | `oras cp` des étiquettes `.sig` puis `.att` | code 0 pour chacune | haute |

**Relectures anonymes** :

| N° | Mesure | Prédit | Confiance |
|---|---|---|---|
| C1-8 | HEAD du manifeste par digest au nouveau chemin | HTTP 200, `Docker-Content-Digest` = la graine | haute |
| C1-9 | Étiquettes du nouveau dépôt | exactement 2 : `sha256-<graine>.sig` (`c940f809`) et `sha256-<graine>.att` (`dd970e4b`), digests lus par HEAD | haute |
| C1-10 | HEAD de la config et des deux couches au nouveau chemin | HTTP 200, tailles égales à celles du manifeste ; rien n'est téléchargé | haute |
| C1-11 | Referrers du digest au nouveau chemin | 0 manifeste (comme G1) | haute |
| C1-12 | Catalogue ; `builds/builders/sbuild-debian13` | N + 1 si le dépôt était absent au départ, N s'il existait déjà ; étiquettes et digests de `builds/builders` inchangés | haute |

**cosign, confiné** (exactement les options de G2, `g1-graine.sh`, ligne 173 : même clé publique de Chains commitée, `--insecure-ignore-tlog=true`, `--registry-cacert` de la CA du PoC ; un refus ne peut pas venir d'une différence d'options) :

| N° | Mesure | Prédit | Confiance |
|---|---|---|---|
| C1-13 | `cosign verify-attestation --type slsaprovenance1` au **nouveau** chemin, par digest | code 0, 2 enveloppes valides, sujet de digest = la graine | moyenne : le sujet garde le nom `builds/builders/...` ; je n'ai pas lu dans le code de cosign qu'il compare le digest seul |
| C1-14 | `cosign verify --key` du `.sig` à l'**ancien** chemin (témoin, jamais fait en G1), puis au nouveau | code 0 aux deux | moyenne : la charge du `.sig` nomme `builds/builders/...` ; si l'ancien échoue aussi, c'est le `.sig` qui n'est pas vérifiable par cette clé, pas la copie |

**Admission, audit, place** :

| N° | Mesure | Prédit | Confiance |
|---|---|---|---|
| C1-15 | Dry-run serveur d'un pod nu dans `builds` (forme de `essai-aa-prefetch` de V : runc, compte `build`, limites par défaut de Tekton, commande `true`), image `sc-stockage.poc.test:5000/plateforme/graines/sbuild-debian13@sha256:<graine>` | admis ; aucun pod créé | haute (par lecture des politiques) |
| C1-16 | Loki par Grafana : `sum(count_over_time({noeud="sc-stockage", source="audit-zot"} \|= "plateforme/graines" [1h]))` | au moins une ligne, lue avec reprises toutes les 15 s jusqu'à 90 s (forme de `loki_pod` de V) : un zéro immédiat serait un délai de collecte, pas un écart | moyenne : le contenu des lignes d'audit n'est pas relu ici |
| C1-17 | `disque_utilise_ratio` après (au moins 2 minutes après la copie) | hausse inférieure à 0,04 sur chaque point | moyenne |
| C1-18 | Confinement et secrets | `TUF_ROOT` vide ; 0 requête refusée par le mandataire mort ; dossier d'authentification vide à la sortie | haute |

## Règles du passage

- **Essai hors réseau d'abord**, après l'accord et avant la copie : les mêmes `oras cp` vers une disposition d'essai sous `~/.cache/supply-chain-poc/16/c1/essai` (pas dans le scratchpad, qui est sous `/tmp`), contrôlée par `verifier`, puis effacée.
- **Arrêt** : un KO de C1-1 à C1-4 arrête avant toute écriture. Après la copie, un KO de cosign (C1-13, C1-14) ou de l'admission (C1-15) **ne retire rien** : `poc-ecriture` n'a pas `delete`. L'emplacement redevient alors une décision avec toi avant C2.
- **Irréversible par la session** : retirer le dépôt demanderait une action sur la VM de Zot, donc ton accord. Le nom `plateforme/graines/sbuild-debian13`, « modifiable » dans le cadrage, **ne l'est plus après l'écriture** sans ce retrait.
- **Journal** : `c1-graine.log`, refusé s'il existe (un premier passage est renommé en `-passageN.log`). Adresses électroniques masquées, `$HOME` remplacé par `~`, lignes à motif jeton masquées. Le journal portera l'adresse de Zot et `sc-stockage.poc.test`, comme celui de G1.
- **Limite gardée** : l'attestation copiée n'est vérifiable par la clé de Chains en service que jusqu'au prochain rejeu de zéro, qui change cette clé (limite déjà écrite dans l'estimation).

## Accord demandé

Accord nommé pour : l'écriture dans le vrai Zot de `plateforme/graines/sbuild-debian13` (image par digest, `.sig`, `.att`) par `poc-ecriture` ; les lectures anonymes de Zot ; un dry-run serveur dans `builds` (aucun pod créé) ; les lectures de Grafana (Loki et Prometheus) par le compte auditeur. Ni pod, ni VM touchée, ni signature, ni installation ; l'amorce n'est pas tirée. Le script est écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé.

## Résultats (passage du 05/12)

Accord « **Écrire (Reco.)** », 2026-12-05T22:18:21Z (heure lue dans le journal de la session). Script [`c1-graine.sh`](c1-graine.sh) : écrit et commité (`cb3b8d18`), relu par le conseiller, corrigé et recommité (`2fb9c94b`), puis lancé. Avant le passage, `sec` (22:20:49Z) et l'essai hors réseau (22:20:53Z, disposition d'essai conforme puis effacée) ont été joués. Journal : [`c1-graine.log`](c1-graine.log), de 22:27:22Z à 22:29:34Z. **0 écart.**

- **Avant toute écriture** : disposition de G1 conforme (C1-1). Dépôt de destination absent (C1-2, HTTP 404). 161 dépôts au catalogue. Témoin complet sur `builds/builders/sbuild-debian13`, avec arrêt fermé : manifeste, deux étiquettes, trois blobs, 0 referrer, `verify-attestation` (code 0, 2 enveloppes) et `verify` du `.sig` (code 0, 1 signature). Le `.sig` de la graine est ainsi vérifié à l'ancien chemin, ce que G1 n'avait pas fait. Compte Loki avant : 0. Disque de sc-stockage : `/` à 0,7322 (C1-4, sous le seuil d'arrêt de 0,75).
- **Copie** (`poc-ecriture`, de 22:27:23Z à 22:27:33Z) : image par digest en 6 s, puis `.sig` et `.att`, code 0 aux trois (C1-5, C1-7). La sortie d'oras porte `Copied` pour les trois blobs et aucun `Exists`, alors que ces blobs existent sous `builds/builders` (C1-6, relevé). Lecture : oras ne les a pas vus présents dans le dépôt de destination et les a envoyés. Fichier d'authentification effacé à la fin des copies.
- **Au nouveau chemin** (C1-8 à C1-14) : manifeste `627a3614`, exactement les deux étiquettes `.sig` (`c940f809`) et `.att` (`dd970e4b`), trois blobs aux bonnes tailles, 0 referrer. **`verify-attestation` : code 0, 2 enveloppes dont le sujet est la graine** (C1-13, prédit en confiance moyenne : tenu). **`verify` du `.sig` : code 0, 1 signature** (C1-14, tenu). Catalogue : un seul dépôt nouveau, `plateforme/graines/sbuild-debian13`, et aucun disparu. `builds/builders` est inchangé (C1-12).
- **Admission** (C1-15) : le dry-run serveur d'un pod nu dans `builds`, à la nouvelle référence, est admis. Aucun pod n'a été créé (0 relu).
- **Audit** (C1-16) : 0 ligne avant, puis 19 lignes d'audit de Zot qui citent `plateforme/graines`, dans Loki par Grafana.
- **Disque** (C1-17) : `/` passe de 0,7322 à 0,7324 deux minutes après la copie. Lecture, sans la taille du disque (absente du journal) : la hausse est très inférieure à ce que 985 Mo ajouteraient sur un disque de quelques dizaines de Go, ce qui va dans le sens d'une déduplication au stockage. Non mesuré directement.
- **Confinement** (C1-18) : `TUF_ROOT` et `DOCKER_CONFIG` vides, 0 requête refusée par le mandataire mort, 0 erreur de curl, dossier d'authentification vide (relu aussi après la sortie).

**Écart d'accord, signalé** : pour montrer qu'aucun pod n'a été créé, le script relit le pod par `kubectl get pod`. Cette lecture du cluster n'était pas nommée dans l'accord.

**Constat pour la suite** : le disque de sc-stockage est occupé à **73,2 %**. C'est près du seuil d'arrêt de C1 (75 %) et de l'alerte `DisqueStockagePlein` (80 %). C1 n'y a presque rien ajouté. C6 (une nouvelle attestation sur la fermeture) et R (pousse un digest déjà présent) devraient peu ajouter, mais ce n'est pas mesuré. Il faudra relever le disque dans leurs prédictions.

**Limites** : toutes les lectures de C1 partent de l'hôte, par l'IP de Zot. Le tirage du nouveau chemin par un nœud (`sc-stockage.poc.test`, containerd) n'est pas mesuré : le dry-run ne tire rien. Il revient au pod d'essai de C2 et sera inscrit dans ses prédictions. L'attestation copiée n'est vérifiable par la clé de Chains en service que jusqu'au prochain rejeu de zéro. Le dépôt ne peut être retiré que par une action sur la VM de Zot (aucun compte n'a `delete`).
