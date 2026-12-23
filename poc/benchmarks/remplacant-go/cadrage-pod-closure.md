# Pod d'essai de prefetch-gomod par closure : préparation à sec

Écrit le 2026-12-23T22:12:28Z. Demande du propriétaire : « Préparer à sec (Reco.) ». Rien n'est posé dans le cluster, ni publié dans Zot, ni signé. Hermeto 0.64.0 reste en service.

## État de départ

- **Le cluster est éteint** : `sc-confiance`, `sc-build`, `sc-stockage` et `sc-replay` sont « fermé » dans libvirt (relevé à 22:06Z). L'état en service n'est donc **pas lu**. Les VM n'ont pas été
  démarrées : ce n'était pas dans la demande. Elles réservent 12, 10 et 6 Gio, soit 28, pour 24 Gio disponibles sur l'hôte à cette heure.
- **À la place** : les manifestes de la branche principale (`696af0d2`), dont `prefetch-gomod`, `prefetch-sortie`, `admission.yaml` et `tekton-defauts.yaml` sont égaux à ceux d'ici ; et le pod d'essai de
  `fermer.py`, admis et réussi le **26/11, non relu depuis** (rejeu de zéro et briques 15 et 16 entre-temps).
- **Sources** : le miroir de la forge du 26/11, commit `6391fd43`, celui de la tâche en service. go.mod, go.sum et le verrou npm y sont égaux à ceux de `poc/sample-app`.

## Ce qui est préparé

- **Tâche** : [pod/prefetch-gomod.closure.yaml](pod/prefetch-gomod.closure.yaml), copie de la tâche en service (version 2) avec quatre différences, nommées dans son en-tête. Même nom de tâche : c'est lui qui donne
  la sortie réseau (443 public, forge, DNS).
- **Pod** : rendu par [banc/pod_closure.py](banc/pod_closure.py), même forme que celui du 26/11. Le script de la tâche y est placé puis lancé sans retouche. Limites du service : 1 CPU, 512 Mio.
- **Banc** : [banc/pod_closure.sh](banc/pod_closure.sh). Les étapes `rendu`, `politiques` et `hote` se jouent sans cluster ; `releve`, `admission`, `publier`, `essai` et `nettoyer` sont écrites,
  **jamais jouées**. Les trois dernières écrivent et exigent un accord.

## Choix de session, à valider par le propriétaire

1. **`closure fetch` (forme native) plutôt que la façade `hermeto fetch-deps`.** Aucune décision écrite ne tranche. Les étapes suivantes ne lisent que `deps/gomod` et `deps/npm`
   (`preparer-deb.yaml`:162 et 166). La forme native donne les SBOM de closure, avec leurs arêtes.
2. **Nom du dossier des sources** : dernier segment de l'adresse du dépôt, sans `.git`, borné à `[a-z0-9._-]` et commençant par une lettre ou un chiffre. Le SBOM a donc `sample-app` pour racine, et non `depot`.
3. **Date des SBOM** : celle du commit (`SOURCE_DATE_EPOCH`). Sans elle, `bom.spdx.json` porterait l'heure du passage, et la fermeture publiée changerait de digest à chaque fois.
4. **Dépôt de l'image** : `plateforme/outils-prefetch-closure`, distinct de celui de l'image en service.

## Effet en aval, nommé et non traité

`publier-fermeture` publie tout sauf `bom.json`. Avec closure, `bom.spdx.json` et `closure.json` entreraient donc dans la fermeture publiée. À décider au moment du second pod (témoin P-consommateurs).

## Prédictions

Le rendu et les politiques ont été joués **avant** ce texte (22:11:58Z à 22:12:07Z) : ce sont des constats, pas des prédictions. Kyverno 1.19.2 hors cluster admet le pod (5 règles sur 5) et refuse les trois témoins
(volume de l'hôte, conteneur privilégié, zone absente), chacun par la règle attendue.

| N° | Prédiction (étape `hote`) | Ce qui la démentirait |
|---|---|---|
| PC-1 | Le script de la tâche, inchangé, sort en 0 sous 1 CPU et 512 Mio sans swap ; clone en https avec l'autorité montée | un code non nul, un arrêt par mémoire |
| PC-2 | 7 fichiers ; racine `sample-app` ; résultats `CHAINS-GIT_URL` et `CHAINS-GIT_COMMIT` écrits | un autre compte, une autre racine |
| PC-3 | Deux passages identiques à l'octet, et identiques à closure lancé sur l'hôte (dossier de même nom, même date) | un octet d'écart |
| PC-4 | `deps/` égal à celui de `fermer.py` au même commit | un fichier d'écart |
| PC-5 | Sept refus, code non nul, sans résultat écrit : commit mal formé, commit absent, dépôt hors de la forge, nom de dépôt non admis, type `pip`, workspace déjà rempli, autorité inconnue | un code 0, un résultat écrit |

**Ce que ce contrôle ne montre pas** : l'admission réelle, la politique réseau, le tirage de l'image par le nœud, l'autorité et la vraie forge, le PVC. La forge est imitée par un serveur https local, sans négociation git.

## Additif avant la mesure de l'aval

Le passage sur l'hôte a eu lieu (22:12:29Z à 22:13:15Z ; verdicts plus bas, une fois l'aval joué). Il a démenti PC-4 : la référence prise (`passage-forgejo-2`) ne demandait que `gomod`. La comparaison
avec `passage-s4b-1`, qui demande aussi `npm`, a été faite à la main **avant** ce texte : un seul écart, `v5.2.3.info`. L'étape `aval` la rejoue et ajoute deux mesures neuves.

| N° | Prédiction (étape `aval`) | Ce qui la démentirait |
|---|---|---|
| PC-6 | Face à la fermeture **publiée par Hermeto** au rejeu du 01/12 : `.zip`, `.mod`, `.info` et `.tgz` égaux à l'octet ; closure n'a pas `list`, `.lock` ni `.ziphash` | un contenu différent, un autre fichier en plus ou en moins |
| PC-7 | L'assemblage de `preparer-deb` (script inchangé, sans réseau) réussit sur les deux fermetures, et les entrées de construction produites sont identiques à l'octet | un échec, un octet d'écart |

**Limite** : l'assemblage tourne ici dans l'image de closure (Go 1.27.5), pas dans celle du service, absente de l'hôte.
