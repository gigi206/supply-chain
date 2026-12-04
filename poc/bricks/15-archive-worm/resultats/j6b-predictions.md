# Brique 15, complément de J6 : trois voies S3 de l'administrateur (prédictions écrites avant la question)

Écrites le 04/12/2026, après l'audit de J7, avant toute question et avant le script. Rien n'est accordé. Le script (`j6b-voies.sh`, script frère, sur le modèle de `j6-seuil.sh`) sera écrit après l'accord et commité avant le passage.

## Pourquoi maintenant

Le point 1 dit « contournement compris ». J6 n'a pas essayé trois voies ouvertes à l'administrateur, propriétaire du bucket. Après le retrait, les mesurer demanderait une nouvelle pose de Rook ; avant, quelques minutes suffisent.

## Ce que le complément ferait

Même chemin que J6 : port-forward vers RGW, clés lues par le script et passées par `-K`, effacées à la sortie. Bucket `archive-essai-2` avec Object Lock (administrateur) ; objet `verrouille` déposé par l'administrateur (il peut donc le lire), COMPLIANCE, **échéance de 3 minutes** sur l'heure du serveur. Puis, par l'administrateur :
1. **Suspendre le versionnement** (`PUT ?versioning`, `Suspended`).
2. **Modifier la configuration du verrou du bucket** : la désactiver (`ObjectLockEnabled` absent), puis poser une rétention par défaut GOVERNANCE d'un jour ; relire ensuite la rétention de l'objet déjà verrouillé.
3. **Poser une règle de cycle de vie** qui expire les versions anciennes après un jour ; relire la règle. **Son effet n'est pas mesurable en quelques minutes** : les pages de RGW gardées par J2 ne donnent pas le rythme du cycle de vie, et l'accélérer (`rgw_lc_debug_interval`) changerait la configuration de Ceph.
4. Après chaque voie : effacement de la version verrouillée par son identifiant (doit rester refusé).
5. Après l'échéance : vidage et suppression du bucket.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| E1 | La suspension du versionnement est refusée sur un bucket à Object Lock (409 ou 400) | haute |
| E2 | La désactivation du verrou du bucket est refusée (400 ou 409) | haute |
| E3 | La rétention par défaut GOVERNANCE est acceptée, mais ne change pas la rétention COMPLIANCE de l'objet déjà déposé | moyenne |
| E4 | La règle de cycle de vie est acceptée et relue ; l'effacement de la version verrouillée reste refusé (403) juste après | moyenne |
| E5 | Après l'échéance, l'objet s'efface, le bucket se vide et se supprime | haute |

## Ce que le complément ne mesure pas

- L'effet réel d'une règle de cycle de vie sur une version verrouillée (rythme non lu, accélération hors de l'accord).

## Résultats (« Complément puis retrait », 2026-12-04T21:10:37Z ; passage de 21:11:28Z à 21:14:50Z, 0 contrôle en échec)

Journal : [`j6b-voies.log`](j6b-voies.log), par [`j6b-voies.sh`](../j6b-voies.sh), commité avant le passage (`ccde3d6c`). Objet `verrouille` déposé par l'administrateur, COMPLIANCE jusqu'à 21:14:30Z ; témoin de départ : son effacement par version refusé (403). Clés effacées à la sortie, port-forward arrêté.

| N° | Tenue ? | Mesure |
|---|---|---|
| E1 | **Tenue** | Suspension du versionnement : **409 `InvalidBucketState`** ; versionnement relu `Enabled` |
| E2 | **Tenue, avec réserve** | Désactivation du verrou : **400 `MalformedXML`** ; `ObjectLockEnabled` relu `Enabled`. Le refus porte sur la forme (le schéma exige `ObjectLockEnabled`, sans valeur pour « désactivé ») |
| E3 | **Tenue** | Rétention par défaut GOVERNANCE d'un jour acceptée (200) ; rétention de l'objet déjà déposé **inchangée** (COMPLIANCE, même échéance) |
| E4 | **Tenue** | Règle de cycle de vie acceptée (200) et relue (1 règle) ; effacement de la version verrouillée toujours refusé juste après. Son effet sur une version verrouillée n'est pas mesuré (rythme du cycle de vie non lu) |
| E5 | **Tenue** | Après l'échéance (heure du serveur 21:14:50Z) : version effacée (204), 0 version restante, bucket supprimé (204) puis absent (404) |

Après chacune des quatre voies, l'effacement de la version verrouillée par son identifiant reste refusé (403 `AccessDenied`).
