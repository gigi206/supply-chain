# Auto-amorçage, G1 : archiver la graine `sbuild-debian13` hors de Zot (prédictions)

Écrit le 05/12/2026, à partir de 2026-12-05T19:42:14Z, après le « continue » du propriétaire (2026-12-05T19:39:27Z, heure lue dans le journal de la session, tronquée à la seconde), lu comme « préparer à sec le jalon suivant ». **Lecture locale seulement** : dépôt et noms de dossiers du cache de l'hôte. Aucune requête vers Zot, le cluster, une VM ou l'extérieur. Le conseiller a relu le choix du jalon et son cadrage **avant l'écriture**, puis ce fichier **après `ab229b80`, avant la question** (retouches : prémisse élargie, provenance en octets bruts, confinement réseau de cosign et d'oras, emplacement, unités, heure de début). Le script s'écrit après l'accord nommé, se commite, est relu, puis se lance.

## Pourquoi ce jalon, et pourquoi maintenant

- Plan de sortie de l'amorce trixie : « Auto-amorçage (Reco.) » (2026-12-05T12:03:18Z) et « Passages seuls (Reco.) » (12:04:12Z), [`q-amorce-trixie.md`](../resultats/q-amorce-trixie.md). Après le 09/12/2026, tout passage qui tire l'amorce est interdit jusqu'à la fin de l'auto-amorçage.
- **Aucune copie de `sbuild-debian13` n'a été trouvée hors de Zot.** Cache OCI de l'hôte : sous `amont/library/`, seulement `debian`. Recherche par nom dans `~/.cache/supply-chain-poc/` (dossiers de secrets, de clés et d'identifiants exclus), le 05/12 : les archives `image.tar` et `builder-*.tar` trouvées pèsent au plus 66 Mo (bancs des 05, 07c et 07d) ; aucune n'a la taille du builder (984 811 520 octets). Une copie sous un autre nom n'est pas exclue. Si Zot est perdu après le 09/12 (un rejeu de zéro le vide), l'image ne peut plus être rebâtie sans tirer l'amorce : il faudrait lever l'interdit, ou renoncer à la chaîne deb jusqu'à la fin du chantier.
- C'est le seul jalon daté de l'auto-amorçage. Il ne prouve pas la viabilité (critère de [`q-amorce-trixie.md`](../resultats/q-amorce-trixie.md) : l'image rebâtie avec elle-même pour amorce a le même digest), il garde seulement la **graine du rejeu**.

## Budget : hors de la brique 16

L'auto-amorçage est un chantier transverse (06, 07d, 08, 09), **hors du budget de la 16** (réponse du 05/12). Ce dossier a donc son propre [`chrono.tsv`](chrono.tsv) ; rien n'est ajouté au chrono de la 16. **L'estimation du chantier n'est pas écrite.** Estimation de ce jalon seul : 1,5 h actives (préparation, script, relecture, passage, résultats).

## Quelle image : lu dans les fichiers

| Image | État lu | Source |
|---|---|---|
| `builds/builders/sbuild-debian13@627a3614…` (builder de la 07d) | **En service.** Rebâtie par le rejeu de zéro du 01/12 (bloc B7, `s5-07d-builder-1`), digest égal à celui attendu (E6), PipelineRun signé par Chains (E9) ; référencée par la tâche signée `construire-deb` | [`rejeu-go-amont-1-reprise-2.log`](../../08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log), lignes 1551 à 1575 ; [`rejeu-go-amont-etat.md`](../../08-trust-plane/resultats/rejeu-go-amont-etat.md), ligne 189 |
| `…@749d746c…` (builder de la 06, S4a) | **Plus rebâtie** par le rejeu sous l'option (b) (E12 retirée). Sa présence dans Zot n'est pas relue | [`rejeu-go-amont-protocole.md`](../../08-trust-plane/resultats/rejeu-go-amont-protocole.md), lignes 253 et 611 |

- `627a3614` a deux couches : la **racine mmdebstrap** (`999a0ae4…`, 287 874 560 octets), **égale à celle de la 06** ([`s4a-comparaison.log`](../../06-deb-sbuild/resultats/s4a-comparaison.log)), qui porte apt, dpkg et mmdebstrap 1.5.7 (A17 de S4a) ; puis le **chroot de sbuild avec Go amont 1.26.11** (`afb00709…`, 696 924 160 octets). Archive tar de l'image : 984 811 520 octets.
- **La graine est donc le builder de la 07d, Go amont compris**, et non celui de la 06. Pour l'auto-amorçage, seule la racine joue le rôle d'amorce ; le chroot Go vient en plus. C'est dit ici, pas tranché : le jalon de viabilité dira quelle image se rebâtit depuis elle-même.
- Les digests sont lus par le script dans ces journaux, jamais recopiés.

## Geste (prévu ; le script le reprendra après l'accord)

- **Un seul hôte, le vrai Zot**, par son adresse depuis l'hôte (`REG_HOTE` de [`commun.sh`](../../08-trust-plane/commun.sh), ligne 11), en HTTPS avec la CA du PoC, **en lecture anonyme** (le rejeu l'a relu ainsi). Aucun identifiant de Zot, aucune écriture dans Zot. Ni ssh, ni démarrage de VM, ni pod, ni signature, ni `virsh`, ni `ping`.
- **Échec fermé** : une première requête `HEAD` du manifeste par digest. Sans HTTP 200, le script s'arrête sans rien écrire. Il n'y a pas de reprise automatique.
- **Provenance, en octets bruts** : Chains range ses signatures et attestations dans le registre (`artifacts.oci.storage: oci`, `storage.oci.encoding-format: dsse`, signataire KMS d'OpenBao : [`chains-config.yaml`](../../08-trust-plane/tekton/chains/chains-config.yaml)). Leur forme dans Zot (étiquettes `sha256-<digest>.sig` et `.att`, ou referrers) n'est **pas vérifiée** : le script lit la liste des étiquettes du dépôt et les referrers du digest, puis copie **tels quels** dans la même disposition OCI les objets qui désignent `627a3614`. Une sortie JSON de cosign ne se remettrait pas dans Zot ; ce qui n'est pas gardé serait perdu avec Zot.
- **Vérification** : `cosign verify-attestation` (cosign 3.1.4 de `mise.toml`) avec la clé publique de Chains commitée ([`chains-cle-publique.pem`](../../08-trust-plane/resultats/chains-cle-publique.pem), `752d2902`), type `slsaprovenance1`, sans journal de transparence. Sa sortie est gardée à côté, pour lecture.
- **Confinement réseau et anonymat** : oras et cosign ne se bornent pas par construction comme le curl de J5. Le script leur donne un `DOCKER_CONFIG` vide (aucun identifiant de l'hôte lu), un `TUF_ROOT` neuf, et un mandataire mort (`HTTPS_PROXY` et `HTTP_PROXY` vers un port fermé de la boucle locale) avec la seule exception de l'adresse de Zot (`NO_PROXY`). Toute requête vers un autre hôte échoue et se lit dans les erreurs. Ce que cosign 3.1.4 joint avec `--key` n'a jamais été relevé (E10 de la 07d ne l'a pas mesuré).
- **Copie** : `oras cp` (oras 1.3.6 de `mise.toml`) par digest vers une disposition OCI dans un **dossier neuf** du cache de l'hôte, rangé comme le cache de `miroir()` pour qu'un rejeu puisse le lire : `~/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13`. Lu par grep le 05/12 : aucun script ne purge `telechargements/oci/` ; ceux qui le lisent (`miroir()`, 09 et 11) visent des chemins fixes sous `amont/` ; rien ne le parcourt pour le pousser dans Zot.
- **Contrôles** : la disposition résout `627a3614` (`oras manifest fetch --oci-layout --descriptor`, comme `miroir()`, sans présumer la forme d'`index.json`) ; le sha256 de chaque blob est recalculé et égal à son nom ; les digests des deux couches sont égaux à ceux du journal du rejeu.
- **L'amorce trixie n'est pas tirée.** Rien n'est modifié dans les 06, 07d, 08 et 09.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| G1 | Zot répond : `HEAD` du manifeste `627a3614`, HTTP 200, en lecture anonyme | moyenne (Zot injoignable le 03/12 ; état des VM non relu) |
| G2 | `cosign verify-attestation` trouve au moins une enveloppe valide dont le sujet est `627a3614` | moyenne (E10 n'a pas été rejoué sur ce builder au rejeu du 01/12 ; clé commitée après le rejeu) |
| G3 | La disposition OCI désigne un seul manifeste, `627a3614`, avec une config et deux couches de 287 874 560 et 696 924 160 octets | haute |
| G4 | Le sha256 de chaque blob recalculé est égal à son nom ; les deux couches sont égales à `999a0ae4…` et `afb00709…` du journal du rejeu | haute |
| G5 | oras et cosign réussissent sous le mandataire mort : aucun autre hôte n'est nécessaire ; `TUF_ROOT` reste vide ; environ 985 Mo lus | moyenne (réseau de cosign avec `--key` jamais relevé) |
| G5b | Au moins un objet de signature ou d'attestation désigne `627a3614` dans Zot, et il est copié tel quel | moyenne (forme non vérifiée) |
| G6 | Place : `/home` garde plus de 75 Gio libres (80 Gio libres par `df -h` le 05/12) | haute |

**Lecture attendue si G1 à G4 tiennent** : la graine est archivée hors de Zot, vérifiable par digest et par sa provenance signée. La viabilité de l'auto-amorçage reste **non mesurée**.

## Variantes, pour la question

| Variante | Effet |
|---|---|
| **Image et provenance** (Recommandé) | Graine, signatures et attestations de Chains gardées ensemble en octets bruts ; G2 dit si la provenance se vérifie avec la clé commitée. Plus un `HEAD` **informatif** sur les trois autres digests cités (`749d746c`, `d8041f9c`, `1475738b`), sans archivage : savoir s'ils sont encore servis, car eux aussi seraient perdus avec Zot |
| Image seule | La graine se vérifie par digest seulement ; signatures et attestations non gardées, perdues avec Zot |
| Pas maintenant | Rien n'est lu. **Prix** : si Zot est perdu après le 09/12, il faut lever l'interdit ou renoncer à la chaîne deb jusqu'à la fin du chantier |

**Portée de l'accord** : la lecture du vrai Zot, en anonyme : une image par digest, la liste des étiquettes de son dépôt, ses referrers, les objets de signature et d'attestation qui la désignent, et trois `HEAD` informatifs (variante recommandée). L'écriture dans le cache de l'hôte seulement. Si Zot ne répond pas, rien n'est démarré : démarrer une VM serait une autre question. Ni pod, ni VM touchée, ni signature, ni écriture dans Zot, ni installation, ni modification des 06, 07d, 08 et 09, ni estimation du chantier.

## Résultats (écrits le 05/12/2026, à partir de 2026-12-05T19:53:55Z)

**Passage** sur « Image et provenance (Reco.) » (réponse à 2026-12-05T19:47:44Z), de 19:53:19Z à 19:53:23Z, 0 écart. Journal : [`g1-graine.log`](g1-graine.log). Script : [`g1-graine.sh`](g1-graine.sh), `52b0aecc`, corrigé en `26d4c298` après la relecture du conseiller, **avant le passage** (complétude des descripteurs, écarts et code de sortie, reprise après G1, étiquettes illisibles en KO, referrers hors Chains en écart), et essayé hors réseau (copies de disposition à disposition, contrôle OK, puis KO sur une couche retirée).

| N° | Verdict | Mesure |
|---|---|---|
| G1 | **Tenue** | `HEAD` du manifeste `627a3614`, HTTP 200 en lecture anonyme, type `application/vnd.oci.image.manifest.v1+json` |
| G2 | **Tenue** | `cosign verify-attestation` : code 0, 2 enveloppes valides (`https://slsa.dev/provenance/v1`, buildType `slsa-tekton`), sujet = la graine pour les deux, avec la clé de `752d2902` |
| G3 | **Tenue** | La disposition résout `627a3614` ; config `ff14a192…`, deux couches `tar` non compressées de 287 874 560 et 696 924 160 octets ; config, couches et objets de signature présents sur le disque, à la bonne taille |
| G4 | **Tenue** | 11 blobs, 985 077 670 octets, sha256 égal au nom pour tous ; couches égales à `999a0ae4…` et `afb00709…` du journal du rejeu |
| G5 | **Tenue** | Aucune requête refusée par le mandataire mort : aucun autre hôte que Zot n'a été nécessaire ; `TUF_ROOT` et `DOCKER_CONFIG` vides à la fin ; 0 erreur de curl |
| G5b | **Tenue** | La forme est lue : **étiquettes** `sha256-627a3614….att` (manifeste de 795 octets) et `.sig` (manifeste de 626 octets), seules étiquettes du dépôt avec la graine ; **0 referrer**. Les deux objets sont copiés tels quels ; seule l'attestation est vérifiée, **le `.sig` n'est pas vérifié** |
| G6 | **Tenue** | Disposition : 985 078 506 octets ; `/home` : 79 Gio libres |

**HEAD informatifs** : `749d746c`, `d8041f9c` et `1475738b` répondent **HTTP 404** : ils ne sont plus servis par Zot. Seule `627a3614` subsiste, et elle est maintenant gardée hors de Zot. Conséquence, écrite comme un fait, sans requalifier : `749d746c`, le builder « de la 06 » nommé pour l'amorce de Debian 12 ([`verdict-j3.md`](../resultats/verdict-j3.md), question 2), n'existe plus dans Zot ; la seule image `sbuild-debian13` qui reste est `627a3614`, de même couche racine, avec Go amont en plus. La ligne « 740 Mo publiés » de [`p1-place-sc-stockage.md`](../resultats/p1-place-sc-stockage.md) est périmée.

**Lecture** : la graine du rejeu est archivée dans `~/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13`, vérifiable par digest et par sa provenance signée. La sortie de cosign est gardée à côté, pour lecture.

**Limites.**
- **Clé de Chains** : lu dans git, le rejeu de zéro du 01/12 a commité des « clés publiques neuves » (`752d2902`), et le fichier a changé de contenu à chacun de ses cinq derniers commits. Après un prochain rejeu de zéro, la signature et l'attestation gardées ne se vérifieront qu'avec la clé de `752d2902`, pas avec la clé du nouveau rejeu.
- **Confinement** : « aucun autre hôte » repose sur le fait qu'oras et cosign honorent les variables du mandataire ; aucun témoin négatif ne l'a montré (le lancer joindrait un hôte non accordé si elles n'étaient pas honorées).
- **Restauration** dans Zot non essayée : elle demande une écriture dans le vrai Zot (accord nommé).
- **Génération 0** : l'image a été bâtie par l'apt et le dpkg de l'amorce trixie ; la graine ne lève pas cette limite. La viabilité de l'auto-amorçage reste **non mesurée**.
- L'avertissement de cosign sur le journal de transparence ignoré est attendu (`transparency.enabled: "false"` dans la configuration de Chains).
