# Auto-amorçage, pose de la liste revue dans la ConfigMap de la porte (suite de C4 + C5)

Écrit à sec le 06/12/2026, après « continue » (2026-12-06T21:45:16Z, heure lue dans le journal de la session). Aucune commande
`kubectl` dans ce tour, même en lecture : la lecture de la ConfigMap est la première mesure du script, sous l'accord.

## Ce que fait la pose

- **Objet** : ConfigMap `porte/porte`, seule clé `taches.yml`. La liste de `c1342317` (empreinte `8951cb81a52b01aa`, 16 premiers
  caractères du sha256) remplace la liste en service.
- **Liste en service, prédite** : celle de `2a4ce9d0` (D2), empreinte `f21ec945501be82d`. Appuis : J0 du rejeu du 01/12
  (`07d-deb-go126/resultats/rejeu-bloc-go-amont-4/porte-go-9-juger.log`, ligne 3) et aucun commit sur `taches.yml` entre
  `2a4ce9d0` et `c1342317` (`git log`). La liste d'avant est **lue dans la ConfigMap**, pas dans git.
- **Lecteurs** : seuls les Jobs de la porte, créés à la demande (`08-trust-plane/politique/porte-job.yaml`, volume `configMap`,
  ligne 219). Aucun lecteur périodique (lecture faite avant `3b223849`).
- **Diff** : celui de `c1342317` (deux références remplacées, neuf lignes de commentaires), à relire par toi avant toute poussée.

## Ce que la nouvelle liste change pour le deb en service `17cc214b` (lecture)

La porte consulte la liste à trois endroits pour ce deb. Le quatrième artefact, le builder, n'est pas jugé.

| Endroit | Artefact en service | Tâches de sa provenance | Effet du retrait de `4dac0609` et `ee7e49ac` |
|---|---|---|---|
| `trusted_task` (bibliothèque de ec) sur la provenance du deb | `17cc214b` | `construire-deb@fc29f221`, `preparer-deb@588617b8`, `publier-image@d21931f3` (`07d-deb-go126/resultats/construction-go-4-provenance.log`, lignes 22 à 24) | aucun : les trois restent dans la liste (P-1 du banc de C4 + C5, 3 sur 3) |
| `porte.fermeture_plateforme`, fermeture des sources | `builds/fermetures/sample-app-sources@50dc73f7` (même journal, ligne 18) | `prefetch-gomod` et `publier-fermeture` | aucun : ni l'une ni l'autre n'est une référence retirée (les retirées sont `prefetch-deb` et `construire-builder`) |
| `porte.fermeture_plateforme`, fermeture deb | `builds/fermetures/sample-app-deb@e47f8719` (`construction-go-4-preparer.log`, ligne 5) | trois provenances : deux par `prefetch-deb@4dac0609`, une par `prefetch-deb@0af5fd86` (C6) | admise par `some att` (`porte.rego`, ligne 156) grâce à celle de C6 : M-1 et M-2 du banc ; P-2, 2 sur 2 |
| builder de `construire-deb` | `builds/builders/sbuild-debian13@627a3614` (ligne 20), égal à la graine au bit près (V) | `construire-builder@ee7e49ac` | **hors du jugement** : `porte.rego`, lignes 87 et 88 (« la provenance de l'image de build de construire-deb », dette de la 06) |

Le retrait de `ee7e49ac` est donc sans effet sur la porte, par lecture. Il agit sur les `prealables` des scripts anciens
(réserves de `c45-predictions.md`), pas sur le jugement.

## Déroulé prévu

Le script est **neuf**, sous `auto-amorcage/`, et source `08-trust-plane/politique.sh` comme `07d-deb-go126/porte-go-9.sh`. Les
étapes `poser` des scripts `porte-go*.sh` refuseraient (`AVANT=ef20de14`, `NOUVELLES`). Le script est écrit après l'accord, commité,
relu par le conseiller, recommité, puis lancé. Il s'arrête au premier `KO`.

1. **`temoin`**, avant tout changement :
   - accord recopié dans le journal ; liste du dépôt égale à HEAD et empreinte `8951cb81` ;
   - empreinte de `taches.yml` dans le cluster égale à `f21ec945`, sinon arrêt sans patch ;
   - liste du cluster sauvée dans `~/.cache/supply-chain-poc/16/pose/taches-avant.yml`. Si ce fichier existe déjà, le script
     l'admet seulement si son empreinte égale celle du cluster (relance après un arrêt au témoin), et refuse sinon : relancé après
     le patch, il sauverait sinon la nouvelle liste comme liste d'avant ;
   - aucun PipelineRun en cours dans `builds` ;
   - passage d'horodatage (attente du CronJob `horodatage`, chaque minute, lecture seule), puis Job de la porte
     `porte-16-pose-temoin` sur `17cc214b` sous la liste en service. Le dernier verdict archivé date du 01/12 : depuis, le scan, la
     VSA ou l'horodatage ont pu bouger sans lien avec la liste. Seul l'écart entre ce témoin et le Job d'après est imputable à la
     pose.
2. **`poser`** : patch de la seule clé `taches.yml`, depuis le fichier du dépôt (méthode de `porte-go-9.sh`), puis contrôles.
3. **`juger`** : passage d'horodatage, Job `porte-16-pose-apres` sur `17cc214b`, comparaison au témoin.
4. **`retour`**, automatique sur l'écart défini plus bas **et sur toute sortie entre le patch et une comparaison conforme** (KO de
   P-2 ou P-3, passage d'horodatage non vu en 200 s, Job sans verdict, erreur) : même patch depuis `taches-avant.yml`, empreinte
   recontrôlée, autres clés inchangées. Puis arrêt : décision avec toi. J-1 et J-2 comptent les écarts sans sortir (comme `mesure`
   de `porte-go-9.sh`, pas `attendu`), pour que le retour s'exécute.
5. **Relevé Grafana**, en lecture seule (compte auditeur, comme `07d-deb-go126/releve-grafana-etape7.sh`) : comptes de lignes
   seulement.

Les deux Jobs restent dans l'espace `porte`, comme les précédents. `juger()` de `politique.sh` supprime d'abord un Job du même nom
(`--ignore-not-found`) : les noms sont neufs, rien n'est supprimé. Les journaux passent par `sed "s#$HOME#~#g"` avant `tee`, avec le
masque jeton|token. Ils porteront `sc-stockage.poc.test` (liste de relecture avant poussée).

## Prédictions

| Id | Mesure | Prédiction | Confiance |
|---|---|---|---|
| T-1 | liste du dépôt : modifications hors commit ; empreinte | 0 ; `8951cb81a52b01aa` | haute |
| T-2 | empreinte de `taches.yml` dans le cluster | `f21ec945501be82d` | haute |
| T-3 | Job témoin : succès de ec, violations, avertissements | `true`, aucune, `trusted_task.tagged` | haute |
| T-4 | Job témoin : règles `porte.*` parmi les succès | `construction_kata`, `fermeture_plateforme`, `image_signature`, `preparation_appariee`, `taches_vues` | haute |
| T-5 | Job témoin : horodatage | `ok`, enveloppes toutes couvertes (compte non prédit, 8 au 01/12) | moyenne |
| T-6 | Job témoin : VSA | `ok` | moyenne (validité de la VSA non relue) |
| T-7 | Job témoin : scan | `ok` ou refus | basse (fraîcheur exigée de 24 h ; date du dernier scan non relue) |
| P-1 | patch ; empreinte du cluster après | code 0 ; `8951cb81a52b01aa` | haute |
| P-2 | références dans le cluster | `0af5fd86` et `4a50d537` : 1 chacune ; `4dac0609` et `ee7e49ac` : 0 ; 21 en tout | haute |
| P-3 | autres clés de la ConfigMap (empreinte) | inchangées | haute |
| J-1 | Job d'après : succès, violations, avertissements | égaux au témoin | haute (lecture et M-1) |
| J-2 | Job d'après : règles `porte.*` parmi les succès | égales au témoin, `fermeture_plateforme` comprise | moyenne (voir plus bas) |
| J-3 | Job d'après : horodatage, VSA, scan (champs 7, 9, 11) | égaux au témoin | moyenne (deux Jobs à quelques minutes d'écart) |
| G-1 | Loki : lignes citant `porte-16-pose-apres` (3 h) | au moins une, sous `job=evenements-k8s` | moyenne |
| G-2 | Loki : lignes citant `configmaps` et `porte` (3 h) | au moins une | basse (journal d'audit de l'API non relu pour ce cas) |

**Bilan prédit** : 15 mesures, toutes conformes, T-7 et G-2 exceptés, qui peuvent ne pas l'être sans conséquence sur la pose.

**J-2, confiance moyenne** : M-1 et M-2 du banc ont joué une provenance **reconstruite** depuis `_prov_fd` du fichier de test
(`c45-banc.sh`, lignes 147 à 190), avec la référence de `prefetch-deb` remplacée, et non l'énoncé réel de C6. Le Job d'après est donc
la première mesure réelle de `_prefetch` (`porte.rego`, lignes 160 à 177 : deux tâches, `IMAGE_URL`, sujet, `builder.id`)
sur cet énoncé. Le retour automatique couvre ce risque.

**Limite** : J-1 et J-2 ne distinguent pas les deux listes, car le deb est admis sous l'une comme sous l'autre (M-4 du banc). La
preuve que la porte lit la nouvelle liste vient de P-1 et P-2 (ConfigMap montée par le Job) et du banc (M-3 : les deux anciennes
provenances seules sont refusées sous la nouvelle liste). Un témoin négatif dans le cluster demanderait une image dont la fermeture
ne porte que les anciennes provenances : je n'en ai pas cherché. **Après la pose, « la porte refuse les anciennes tâches » restera
non mesuré dans le cluster** ; la consignation le dira tel quel.

## Branches d'échec

- **T-2 différent** : arrêt avant le patch, rien n'est posé. La liste en service n'est pas celle qu'on croit : décision avec toi.
- **T-3 ou T-4 différent, ou témoin sans verdict (`ERREUR|…`)** : arrêt avant le patch. La porte a bougé sans lien avec la liste :
  décision avec toi.
- **T-5 à T-7 en refus au témoin** : pas d'arrêt. Seule la comparaison compte.
- **Après le patch, écart sur J-1 ou J-2, ou Job d'après sans verdict** : retour automatique à la liste d'avant (R-1 : empreinte
  `f21ec945`, autres clés inchangées), puis décision avec toi.
- **Écart sur J-3 seulement** : pas de retour, consigné.
- **Patch en échec** : empreinte relue ; si elle vaut toujours `f21ec945`, rien n'est à rendre.
- **Toute autre sortie après le patch** (P-2, P-3, passage d'horodatage, Job d'après sans verdict, erreur du script) : retour
  automatique, comme ci-dessus. La nouvelle liste ne reste jamais posée sans comparaison conforme.

## Variante, non recommandée d'office

Le quatrième argument de `juger()` permet de juger sous une **ConfigMap d'essai** portant la nouvelle liste, sans toucher celle en
service. Elle coûte un objet de plus à créer puis à retirer, et ne pose pas la liste : la pose resterait à faire.

## Ce que l'accord couvrirait

Commandes, toutes dans le cluster ou vers Grafana, par le script :

- lecture : `kubectl get cm -n porte porte`, `kubectl get pipelineruns -n builds`, `kubectl get jobs -n horodatage` (passages),
  `kubectl get pod` et `kubectl logs` des deux Jobs ;
- écriture : `kubectl patch cm -n porte porte` (clé `taches.yml`), deux `kubectl create` de Job dans `porte`, précédés chacun de
  `kubectl delete job --ignore-not-found` sur un nom neuf ; le patch de retour, seulement sur écart ;
- Grafana : requêtes de lecture `/api/ds/query` par le compte auditeur.

Il ne couvrirait ni OpenPGP, ni `repetition`, ni aucune signature, ni la poussée.

Ajouts à la liste de relecture avant poussée : `sc-stockage.poc.test` dans les journaux ; l'IP de Grafana (192.168.161.13) dans le
script, comme dans `releve-grafana-etape7.sh`.

## Question

Texte envoyé après le commit de ce fichier :

> Pose de la liste revue (c1342317) dans la ConfigMap de la porte. Deux natures d'accord en une question : un changement de
> politique du cluster (patch de la seule clé `taches.yml` de `porte/porte`), puis deux Jobs de la porte dans l'espace `porte` (témoin
> sous la liste en service, puis après le patch, sur le deb en service `17cc214b`). Lectures du cluster et de Grafana (compte
> auditeur). Retour automatique à la liste d'avant, sauvée depuis le cluster, sur écart de ec ou des règles `porte.*` entre les deux
> Jobs, et sur toute sortie entre le patch et une comparaison conforme. Après la pose, « la porte refuse les anciennes tâches »
> restera non mesuré dans le cluster (seulement au banc). Le script est écrit après ta réponse, commité, relu par le conseiller,
> recommité, puis lancé.

1. **Poser (Reco.)** : témoin, patch, Job d'après, retour automatique comme décrit.
2. **ConfigMap d'essai** : juger d'abord sous une copie portant la nouvelle liste, sans toucher la ConfigMap en service (un objet de
   plus, créé puis retiré) ; la pose resterait à demander.
3. **Plus tard** : rien n'est lancé.

## Temps

La pose se compte depuis 2026-12-06T21:45:16Z. La pause entre la question et la réponse sera exclue.

**Compté** : de 21:45:16Z à 21:53:10Z (7 min 54 s), puis de 22:21:04Z à la fin de la consignation, 22:31:38ZZ (10 min 34 s), soit **18 min 28 s** pour la pose. Cumul du chantier : **5 h 24 min 29 s**, pour un seuil de 44 h. Les retouches après 22:31:38ZZ ne sont pas comptées.

## Accord

Question posée à 2026-12-06T21:53:10Z. Réponse « **Poser (Reco.)** » à 2026-12-06T22:21:04Z. Les deux heures sont lues dans le
journal de la session.

## Script et banc

- `pose.sh` est écrit après l'accord (`f25bece9`), puis relu par le conseiller. Retouches demandées et faites (`b4944f13`) :
  - nom de Job neuf à chaque passage : `16-pose-temoin-HHMMSS` et `16-pose-apres-HHMMSS` ;
  - verdict du témoin écrit seulement après T-3 et T-4, et recontrôlé par `pose` ;
  - `sed -u` ; ligne « # fin » écrite même en échec ;
  - commentaire du piège corrigé.
  Ces retouches n'ont pas été relues.
- **Écart de nom** : les prédictions nommaient les Jobs `porte-16-pose-temoin` et `porte-16-pose-apres`. Ils portent un suffixe
  horaire (`-222910`, `-223009`). G-1 cherche le préfixe et n'en est pas affecté.
- `pose-banc.sh`, sur l'hôte seul, est demandé par le conseiller et n'est pas prédit par écrit. Journal [`pose-banc.log`](pose-banc.log),
  2026-12-06T22:28:44Z : **15 OK, 0 KO**.
  - Le piège de retour s'exécute, est journalisé et rend un code non nul, sur un `exit` explicite (B-1) comme sur une commande en
    échec (B-1b).
  - Sortie conforme : pas de piège (B-2).
  - Les tubes de P-2 donnent les comptes attendus sur les deux listes (B-3).
  - L'aller-retour par `jq` redonne `f21ec945` et `8951cb81` (B-4).

## Résultats

Les trois étapes sont lancées en arrière-plan, le témoin seul d'abord, puis `pose` et `grafana` après la lecture de son journal.

**`temoin`**, de 22:28:53Z à 22:29:17Z ([`pose-temoin.log`](pose-temoin.log)) : T-1 à T-7 conformes.
- La liste en service vaut `f21ec945` (21 références). Elle est sauvée depuis le cluster.
- Job `porte-16-pose-temoin-222910` : ec en succès, sans violation, `trusted_task.tagged`.
- Les cinq règles `porte.*` figurent parmi les succès.
- Horodatage 8/8, VSA `ok`, scan `ok` (6 énoncés).

**`pose`**, de 22:29:27Z à 22:30:17Z ([`pose-pose.log`](pose-pose.log)) :
- P-1 : code 0, la liste du cluster vaut `8951cb81`.
- P-2 : `0af5fd86` et `4a50d537` présentes, `4dac0609` et `ee7e49ac` absentes, 21 références.
- P-3 : les autres clés sont inchangées (`7a27c02b`).
- Job `porte-16-pose-apres-223009` : J-1, J-2 et J-3 sont **égaux au témoin**, `fermeture_plateforme` comprise. Le Job n'affiche
  pas la liste qu'il a lue. Que la fermeture `e47f8719` ait été admise sous la nouvelle liste, donc par la provenance de C6, repose
  sur une chaîne : P-1 mesuré avant le Job, montage de la ConfigMap par le Job (par lecture : `porte-job.yaml`, ligne 219), et M-3
  au banc (les anciennes provenances seules sont refusées sous la nouvelle liste).
- Aucun retour.

**`grafana`**, deux passages :
- Passage 1, à 22:30:17Z, soit une cinquantaine de secondes après le patch ([`pose-grafana-passage1.log`](pose-grafana-passage1.log)) :
  G-1 conforme (18 lignes sous `job=evenements-k8s`) ; **G-2 en écart**, aucune ligne citant à la fois
  `namespaces/porte/configmaps/porte` et `patch`.
- Passage 2, à 22:34:05Z, sur avis du conseiller ([`pose-grafana.log`](pose-grafana.log)) : G-1 conforme (18 lignes sous
  `job=evenements-k8s`, 14 sous le journal) ; **G-2 conforme**, 9 lignes sous `job=loki.source.journal.journal`.
- L'écart du passage 1 tenait donc au délai d'ingestion du journal d'audit, pas à son absence : le patch de la ConfigMap est
  consultable dans Grafana.

**Bilan** : 15 mesures, toutes conformes au passage 2 de `grafana` (G-2 en écart au passage 1, par délai d'ingestion), aucun
retour.

**État** : la porte en service fait confiance à `prefetch-deb@0af5fd86` et `construire-builder@4a50d537`, dont l'image est la
graine. Elle ne fait plus confiance à `4dac0609` ni à `ee7e49ac`, dont l'image est l'amorce. Le deb en service reste admis.

**Non mesuré** :
- **« la porte refuse les anciennes tâches » n'est pas mesuré dans le cluster**, seulement au banc (M-3) ;
- `repetition` d'OpenPGP.

**Conservé** : la liste d'avant reste dans `~/.cache/supply-chain-poc/16/pose/taches-avant.yml` pour un retour (étape `retour`,
sur demande). Les Jobs restent dans l'espace `porte`, comme les précédents.

**Suite**, chacune avec son accord : OpenPGP (correction des noms en `./`, prédictions et mesure de `repetition`, puis son commit),
puis Z.
