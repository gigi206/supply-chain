# Prédictions : publication et attestations de lien du deb neuf (O5, partie Zot), étape 7 de la 07d

Écrites le 2026-11-26T22:59:02Z (`date -u`), avant tout lancement de [`signes-go.sh`](../signes-go.sh) et de son
[banc](../signes-go-banc.sh). Copies d'`o5-signes.sh` (133 lignes d'écart) et d'`o5-signes-banc.sh` (57) de la 09, non modifiés ;
données de la 07d par [`lien-go.py`](../lien-go.py), qui importe `o5-signes.py` et `o5-lien.py` de la 09 tels quels.

Mesure faite avant ces prédictions, à déclarer : un essai à sec de `lien-go.py` (`attendus`, puis `construire` deux fois dans
un dossier jetable effacé) a donné les valeurs attendues relues et le layout du dépôt apt `sha256:9764a8ad65da…`, identique aux
deux passages. Ce digest n'est donc pas une prédiction indépendante.

## Banc (hôte seul : faux Zot, faux oras, cosign, curl et kubectl ; sans accord)

- B1 **24 OK, 0 KO** : les 28 vérifications du banc de la 09, moins les 4 d'`essai_attest` ; comptes ramenés à deux objets.

## construire (hôte, sans réseau ; sans accord)

- C1 layout `depot-apt` `sha256:9764a8ad…` (6 membres, chaîne InRelease → Release → 2 index → Packages → deb, aucun de trop) ;
  seconde construction indépendante égale ; deb = manifeste non signé `734e2abd`.

## publier (ACCORD NOMMÉ : écritures définitives dans `signes/**` par `poc-lien` ; refusée de 23:30 à 08:00 UTC)

- P1 configuration de `poc-lien` présente ; deb tiré en anonyme et contrôlé (`o5-zot-controle.py`, un seul fichier `7d39e428`).
- P2 `signes/sample-app-deb@sha256:734e2abd…` et `signes/depot-apt@sha256:9764a8ad…` poussés par `poc-lien`, relus en anonyme,
  sans tag. Si `poc-lien` n'est pas authentifié par le Zot recréé : écart, rien n'est écrit, question au propriétaire.

## attester (ACCORD NOMMÉ : deux signatures par `hashivault://lien`, après `acces_lien`)

- A1 avant l'échéance relue au journal d'`acces_lien` ; secret présent ; SPKI de la clé archivée `b253b5ca…`.
- A2 clé publique de Chains égale au fichier de `ec784132` ; provenance de Chains de `734e2abd` : **4 enveloppes** (comme
  `construction-go-provenance.log`), SLSA v1, sujet = manifeste. Si le rattrapage a reconstruit le deb d'ici là : nombre plus
  grand, relevé comme écart.
- A3 deux prédicats ACCEPTÉ avant signature ; deux `cosign attest` code 0 ; une attestation de lien par objet ; redirection
  fermée ; K5 et K6 tenus.

## verifier (anonyme, sans secret ; sans accord)

- V1 une attestation de lien par objet, aucun tag ; `cosign verify-attestation` avec la clé archivée accepte les deux.
- V2 contrôle indépendant ACCEPTÉ : **deb 17 contrôles, dépôt apt 23**, comme la 09 ; témoins clé jetable refusés (2).

## Réserves écrites d'avance

- Le rpm, le dépôt rpm et l'ancien deb restent absents de `signes/**`.
- La porte ne juge pas l'attestation de lien (réserve de la 09, inchangée).
- `essai_attest` n'est pas rejoué : la forme de la sortie de `cosign attest` et de `verify-attestation` est celle mesurée par la
  09 avec cosign de `mise.toml` (version non relue ici).
