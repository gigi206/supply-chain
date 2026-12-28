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
