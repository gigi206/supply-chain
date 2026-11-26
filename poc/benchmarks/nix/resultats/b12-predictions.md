# Jalon B12 : pose de la clé du cache Nix dans l'OpenBao du cluster, prédictions (écrites à 2026-11-26T23:00:50Z, avant tout passage)

**Accord nommé du propriétaire**, mot pour mot : « Oui, pose-les », en réponse à « Tu donnes l'accord pour les cinq écritures sur l'OpenBao du cluster ? ». La liste est celle de [`b11.md`](b11.md), § « Pose sur le cluster » : moteur `nix-transit/`, réglage d'audit de ce seul moteur, clé `cache` (ed25519, non exportable, sans sauvegarde en clair), politique `nix-signature`, clé publique archivée sous le nom `supply-chain-nix-1`.

**Méthode.** Script gardé [`b12-openbao.sh`](../b12-openbao.sh), calque de `vex-openbao.sh` :
- étape `releve` en lecture seule ;
- étape `pose` qui refuse si un objet existe, puis relit tout ;
- journal contrôlé (le jeton root ne doit pas y figurer).

Il est rejoué d'abord sur un OpenBao jetable ([`b12-banc.sh`](../b12-banc.sh)), puis `releve` et `pose` sont lancés sur le cluster. Aucune signature n'est faite sur le cluster : ni jeton de signataire, ni signature d'essai, qui ne font pas partie des cinq écritures.

| N° | Contrôle | Prédiction |
|---|---|---|
| B1 | Banc, `releve` | OK : objets absents, 4 clés dans `transit/` |
| B2 | Banc, `pose` | 5 écritures, relectures OK. Clés de `transit/` inchangées ; seuls ajouts : le montage `nix-transit/` et la politique `nix-signature` |
| B3 | Banc, `pose` une seconde fois | Refus « un objet de la pose existe déjà », aucune écriture, code 1 |
| B4 | Banc, `releve` relancé sans effacer son journal | Refus « journal déjà présent » |
| C1 | Cluster, `releve` | OK : 2.7.2 descellé ; `chains`, `scanner`, `tsa`, `vex` ; objets absents |
| C2 | Cluster, `pose` | Comme B2. Clé publique de 32 octets écrite dans `cache/cle-publique-openbao.txt` |
| C3 | Cluster, après la pose : audit (`/openbao/data/audit.log`, lecture seule) | Les écritures sur `sys/mounts/nix-transit`, `nix-transit/keys/cache` et `sys/policies/acl/nix-signature` y figurent, par `root` |
