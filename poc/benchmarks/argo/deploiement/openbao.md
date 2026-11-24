# OpenBao du banc : clé, politique, rôle (écrit à sec le 24/11/2026, jamais joué)

OpenBao jetable dans l'espace `openbao` du cluster kind, sur le patron de la 08 (`openbao.sh`) : clé Transit non exportable, authentification JWT, rôle lié à un seul compte. Aucun secret de la plateforme en service n'est repris.

Politique `argo-attesteur` (signer, rien d'autre ; la révocation de son propre jeton vient de la politique `default`) :

```hcl
path "transit/sign/argo-provenance" {
  capabilities = ["update"]
}
```

Rôle JWT, à créer par l'administrateur du banc :

- `role_type` : `jwt` ; `bound_audiences` : `openbao` ;
- `bound_subject` : `system:serviceaccount:attesteur:attesteur` ;
- `user_claim` : `sub` ; `token_policies` : `argo-attesteur` ; `token_ttl` : 5 min ; `token_num_uses` : 2 (signer, se révoquer).

Clé : `transit/keys/argo-provenance`, type `ecdsa-p256`, `exportable` et `allow_plaintext_backup` à faux. Sa partie publique est copiée dans la configuration de l'attesteur, qui refuse toute signature d'une autre clé.

Essais de T5 (clé hors de portée), à jouer en kind :

1. jeton projeté du compte `builds/build` présenté au rôle : refusé (`bound_subject`) ;
2. jeton de l'API de l'attesteur (audience de l'API) présenté au rôle : refusé (`bound_audiences`) ;
3. jeton du rôle utilisé pour `transit/export`, `transit/keys` ou une autre clé : refusé ;
4. sortie réseau d'un pod de `builds` vers OpenBao : refusée, si le CNI du banc applique les NetworkPolicy (à vérifier d'abord par un témoin).
