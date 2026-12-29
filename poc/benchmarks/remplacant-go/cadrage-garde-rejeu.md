# Garde du rejeu de zéro : contrôler les entrées de l'hôte avant de détruire les VM

Demande : « Oui, prépare-le ». Portée annoncée : préparer à sec un correctif de `rejeu.sh` pour qu'il vérifie toutes les entrées avant de
détruire les VM, avec ou sans `DISTRO=rke2`, **sans modifier la branche principale**. L'appliquer est une décision à part.

Base : principale `14744e38`. Suite de [cadrage-remise-en-place.md](cadrage-remise-en-place.md).

## Constat, lu avant le correctif

- Les gardes de `rejeu.sh` ne tournent que sous `DISTRO=rke2` et `RESEAU=cilium` ; `distro.sh` prend `k3s` par défaut.
- Même sous `rke2`, plusieurs entrées ne sont contrôlées qu'après la destruction : image Debian, archives de la 08b et de Cilium
  (`verifier_hote`), archives de la 19 et de la 19b, entrées de la 03 et de la 04.
- **Nouveau** : sous `k3s`, `k3s.sh` lit `08/telechargements/k3s`, **absent de l'hôte**. Le relevé précédent ne le disait pas. `controle` de
  `remise_en_place.sh` à 0 ne vaut donc que sous `rke2`.

## Correctif

- `08-trust-plane/entrees-hote.sh`, neuf, en lecture seule. Les empreintes sont lues dans les scripts qui les épinglent, jamais recopiées ;
  une épingle introuvable est un écart. Aucune variable ne permet de les remplacer.
- `rejeu.sh` l'appelle juste avant `etape démontage`, si cette étape va être jouée : `DEPUIS` vide ou égal à `démontage`.
- Entrées contrôlées : image Debian ; archives de la distribution choisie ; Cilium (sauf `k3s` avec `flannel`) ; app-layout ; trois arbres de la 03 ;
  archives de la 19 et de la 19b ; chemins Nix de F2 ; deux comptes VEX ; graine ; M4a ; `banc-digest`.
- Graine et M4a sont exigées dans tous les modes, même si `k3s` ne les lit pas : la destruction efface leur autre copie (Zot, `08/travail`).

Non couvert, à dire et non fait : `confiance:vm -- detruire` lancé seul ; l'absence d'`ACCORD` sous `k3s` ; le défaut `k3s` de `distro.sh`, qui
remplacerait le cluster RKE2 si toutes les entrées étaient là ; les entrées que le relevé statique n'a pas vues.

## Prédictions, écrites avant le script et le banc

Banc : copie jetable, `env -i`, `HOME` déplacé, faux `mise` en tête de `PATH` qui inscrit les appels sans rien lancer (patron de
`rejeu-go-amont-branchement-banc.sh`). Le cache jetable est une copie, sans lien dur ; les deux archives k3s y sont fabriquées, et leurs deux
épingles changées dans la copie.

- **GR-0** : le vrai `mise` et `virsh` sont inatteignables depuis le banc, vérifié avant tout cas.
- **GR-1** : **avant** le correctif, sans variable et avec un cache vide, `confiance:vm -- detruire` est appelé.
- **GR-2** : **après**, cache complet, sous `k3s` puis `rke2` : code 0 et liste des appels identique à celle d'avant le correctif.
- **GR-3** : **après**, chaque entrée retirée une à une, puis altérée une à une, sous les deux distributions : code 1, aucun appel à
  `detruire`, un seul écart, qui nomme l'entrée.
- **GR-4** : `entrees-hote.sh` sur le vrai cache : 0 écart sous `rke2` ; sous `k3s`, deux écarts, les deux archives k3s.
- **GR-5** : `DEPUIS=J2` avec un cache vide : garde non appelée, appels identiques à avant ; `DEPUIS=démontage` : garde appelée, arrêt.
- **GR-6** : `k3s` avec `RESEAU=flannel` : Cilium absent toléré ; sous `rke2`, jamais.
- **GR-7** : une épingle introuvable dans son script : écart nommé, arrêt.
- **GR-8** : le correctif s'applique sur la tête de la principale, et avec `bascule/principale.patch` dans les deux ordres, même résultat.
- **GR-9** : le banc de branchement existant donne le même bilan avant et après, une fois `entrees-hote.sh` ajouté à ses factices.
- **GR-10** : le vrai cache et la principale sont inchangés.

## Résultats de la première version (commit `38c8e136`, remplacée : voir le complément)

*Journal de ce passage : dans ce commit ; le fichier courant est celui du complément.*

Correctif : [garde-rejeu/principale.patch](garde-rejeu/principale.patch) (deux fichiers : `entrees-hote.sh` neuf, cinq lignes ajoutées à `rejeu.sh`,
aucune retirée). Banc : [banc/garde_rejeu.sh](banc/garde_rejeu.sh). Journal : [resultats/garde-rejeu.txt](resultats/garde-rejeu.txt),
2026-12-28T22:30:14Z à 22:37:51Z, principale `79d77ae3`. **29 contrôles, 0 écart, au second passage.** Le correctif s'applique aussi sur `ef01b233`.

Premier passage : 8 écarts, tous dus au banc et corrigés sans toucher au correctif. Six venaient d'une copie de sauvegarde en lecture seule qui
faussait GR-3 et GR-6 ; un, d'un motif qui lisait les commentaires (GR-0) ; un, de l'autre session, qui écrivait dans la principale (GR-10 ne
regarde plus que `08-trust-plane` et `mise.toml`).

- **GR-0 à GR-10 : tenues.** GR-1 mesure ce qui n'était que lu : avant le correctif, sans variable et avec un cache vide, la destruction est appelée.
- GR-3 : 48 cas sous `k3s`, 60 sous `rke2`, tous arrêtés avant la destruction, avec le bon motif. Deux entrées, le chart de Cilium et `web/dist`, sont
  relues par deux contrôles et donnent deux écarts : la prédiction disait un seul. Pour le mot de passe, « altéré » veut dire droits ouverts : sa
  valeur n'a pas d'empreinte.
- GR-4 : sur le vrai cache, `rke2` 26 entrées et 0 écart ; `k3s` 21 entrées et 2 écarts, les deux archives k3s. Une fois le
  correctif appliqué, un oubli de `DISTRO=rke2` serait donc arrêté, tant que ces archives manquent. **Aujourd'hui, sans le correctif, il ne l'est pas**
  (GR-1) : les VM seraient détruites, puis `k3s.sh` s'arrêterait.
- GR-9 : le banc de branchement donne 42 OK et 4 KO avant comme après ; ces 4 KO existaient déjà.

**Pas éprouvé** : `rejeu.sh` corrigé avec le vrai `mise`, et un rejeu de zéro. **Pas appliqué** à la principale. Le contrôle dure moins de dix secondes.

## Complément : entrées oubliées par la première liste

Écrit à 2026-12-28T22:44:33Z, après la relecture du commit `38c8e136` et **avant** la reprise du script. La première liste n'avait pas été
recoupée avec toutes les étapes qui suivent le démontage. Relecture étape par étape de `rejeu.sh` :

| Entrée relue après la destruction | Étape | État sur l'hôte | Suite |
|---|---|---|---|
| **Archives Grype 0.104.1 et Syft 1.38.0** (`07a/telechargements`) | « 07a (G2) » | **absentes** | contrôlées |
| Chaînes Go 1.26.9, 1.26.10, 1.26.11 (`outils/gomodcache`) | Kyverno, F2, voie D | intactes (empreinte de module recalculée) | contrôlées |
| Arbre Kyverno 1.19.2 corrigé et ses modules | « 08 (Kyverno corrigé) » | intacts (`go mod verify`) | contrôlés |
| `pip` de Hermeto, busybox, BuildKit et runc de Nix | F2, voie D | présents | contrôlés, par exécution |
| Comptes de Zot `poc-replay` (si `POUSSER_VSA=1`) et `poc-lien` (si `REJOUER_09=1`) | « 10 (VSA) », 09 | présents | contrôlés |
| oras, Tekton, TSA, Kata, Kyverno, `conforma-policy`, `tekton-lint`, roues de Hermeto | leurs étapes | retéléchargés si absents | non contrôlés : réseau |
| `08/secrets/taches.key` et les autres clés | J2, J6 | présentes | non contrôlées sous `k3s` : recréées si absentes |
| Lot de certificats d'Ubuntu (`16/u24-ca`) | aucune : `rejeu` ne pose pas ce ConfigMap | présent | sans objet |
| `07a/g0/scan-ok.json` | « 07a (G4) », `g4_verifier` | présent | non contrôlé : absent, le script saute la comparaison |
| `packaging` (`05-rpm-mock/s1.sh`) | aucune : `amorce` et `m3_reseau` ne le lisent pas | présent | sans objet |

**Conséquence : le rejeu est injouable aujourd'hui, même sous `DISTRO=rke2`.** Il détruirait les VM, puis s'arrêterait à « 07a (G2) ».

Second changement : l'appel passe **avant** les contrôles d'entrée des blocs 05 et 07d, qui créent des journaux au nom de `TAG_05` et `TAG_07D`. Un
refus de la garde ne consomme ainsi aucun des deux.

Mesure faite avant d'écrire : `go list` dans l'arbre de Kyverno écrit un petit fichier dérivé du dépôt (`v1.19.2.info`) ; avec
`-buildvcs=false`, il n'écrit rien. La garde prend cette option.

Prédictions, en plus de GR-0 à GR-10 rejouées :

- **GR-11** : 36 entrées sous `rke2`, 31 sous `k3s`, quatre de plus avec `POUSSER_VSA=1` et `REJOUER_09=1`. Chaque entrée nouvelle, retirée puis altérée,
  arrête le rejeu comme en GR-3.
- **GR-12** (remplace GR-4) : sur le vrai cache, deux écarts sous `rke2` (Grype, Syft), quatre sous `k3s` (les mêmes et les deux archives k3s).
- **GR-13** : quand la garde refuse, aucun appel à `mise` n'a eu lieu : ni `entree` de la 05, ni `entree` de la 07d.
- **GR-14** : l'arbre de Kyverno, ses modules et les chaînes Go du vrai cache sont inchangés.

### Résultats du complément

Passage final : 2026-12-28T23:12:58Z à 23:41:13Z, principale `ed0632c1`, journal [resultats/garde-rejeu.txt](resultats/garde-rejeu.txt).
**31 contrôles, 0 écart.** Correctif : `entrees-hote.sh` neuf et **six** lignes ajoutées à `rejeu.sh`, aucune retirée.

Un passage complet l'avait précédé, avec des écarts :

- **un défaut de la garde**, corrigé après cette mesure : un `go.mod` retiré d'une chaîne Go n'était pas vu, et la destruction était appelée ;
- un défaut du banc : la sauvegarde d'un lien (busybox) devenait un lien vers un dossier, ce qui a faussé tous les essais suivants ;
- une prédiction fausse : altérer un fichier du correctif de Kyverno donne deux écarts, pas un ; le cas est passé dans la liste à part.

- **GR-0 à GR-3, GR-5 à GR-10 : tenues** sur la nouvelle version : 72 cas sous `k3s`, 92 sous `rke2`, tous arrêtés avant la destruction.
- **GR-11 : tenue pour l'arrêt, fausse pour un nombre** : 36 et 31 entrées comme prévu, mais deux de plus avec les deux variables, pas quatre.
- **GR-12, GR-13, GR-14 : tenues.** Sur le vrai cache : Grype et Syft sous `rke2` ; les mêmes et les deux archives k3s sous `k3s`.
- Durée de la garde sur le vrai cache : 9,3 s.

Réserves :

- les archives k3s, Grype et Syft du banc sont fabriquées, et leurs épingles changées dans la copie, puisque les vraies manquent ;
- non contrôlés : les outils de mise (dont `rootlesskit`), l'évaluation Nix hors ligne de F2 (jouée une fois à la main, réussie), le réseau ;
- `rejeu.sh` corrigé n'a tourné qu'avec un faux `mise` ; aucun rejeu de zéro. La liste vient d'une relecture : elle peut encore avoir un oubli.

- l'empreinte des chaînes Go ne couvre pas les droits des fichiers ; `bin/go` n'est exécuté que pour la 1.26.9 ;
- « réseau » comprend `gh`, connecté à un compte : `politique.sh`, `tekton.sh`, `tsa.sh` et `kata.sh` l'appellent.

**Écriture dans le vrai cache, de mon fait** : la mesure faite avant d'écrire le complément a créé ou réécrit, deux fois, un fichier de 124 octets,
`08/kyverno-correctif/gomodcache/cache/download/github.com/kyverno/kyverno/@v/v1.19.2.info` (date et commit du tag). Je ne sais pas s'il existait
avant. Il est laissé en place : Go le refait à chaque construction de Kyverno. GR-14 part d'un état relevé après cette écriture.

Le correctif s'applique sur `ce0928c8`, et la garde y donne les mêmes deux écarts sous `rke2`.

À reprendre lors de l'application à la principale, sur accord : ajouter `entrees-hote.sh` aux factices de
`resultats/rejeu-go-amont-branchement-banc.sh`, sinon ce banc s'arrête sur la garde.

## Application à la branche principale (29/12/2026)

« Oui » du propriétaire à la question nommant les trois fichiers, en commit local sans poussée. Commit `410027a5` sur
`claude/focused-fermi-ul5y20`, parent `ce0928c8` : `entrees-hote.sh` (identique à celui d'ici), six lignes dans `rejeu.sh`, et le factice
ajouté au banc de branchement. L'autre session a été prévenue avant, et a confirmé n'avoir aucune écriture en cours.

- Banc de branchement, essayé dans un clone jetable avant le commit : 42 OK et 4 KO avant comme après. Les 4 KO sont ceux du passage 3,
  prédits par `16-matrice-complete/auto-amorcage/c45-predictions.md` (liste `E` allongée). La garde est appelée avant le démontage dans
  chaque cas où il a lieu, et ne l'est pas à la reprise par `DEPUIS=`.
- Garde lancée en place : 2 écarts sous `rke2` (Grype, Syft), 4 sous `k3s` (les mêmes et les deux archives k3s). `rejeu.sh` s'arrêtera donc
  avant de détruire les VM tant qu'elles manquent.
- Journal : [garde-rejeu-application.txt](resultats/garde-rejeu-application.txt). Les réserves ci-dessus restent entières : `rejeu.sh` n'a pas
  été lancé.
