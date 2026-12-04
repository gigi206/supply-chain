# OpenBao du service : ce qu'Argo y ajouterait (jalon 1c, passe B2, lu et non jugé)

Variante de service de [`deploiement/openbao.md`](../deploiement/openbao.md) (banc kind, inchangé). Rien n'est posé : jalon 3, avec l'accord qui lui est propre. Les commandes viendraient de `openbao.sh` de la 08, sur le patron de Chains (l. 154-162 à `e91e91eb`).

## Objets neufs

- **Clé** `transit/keys/argo-provenance` : `ecdsa-p256`, `exportable` et `allow_plaintext_backup` à faux, comme `transit/keys/chains`. Sa partie publique est copiée dans la configuration de l'attesteur, qui refuse toute signature d'une autre clé.
- **Politique** `argo-attesteur` : `update` sur `transit/sign/argo-provenance`, rien d'autre.
- **Rôle JWT** `argo-attesteur` : `role_type=jwt`, `user_claim=sub`, `bound_audiences=openbao`, `bound_subject=system:serviceaccount:attesteur:attesteur`, `token_policies=argo-attesteur`, `token_no_default_policy=true`, `token_type=batch`, `token_ttl=5m`, `token_max_ttl=5m`. C'est la forme du rôle `tekton-chains`.

`auth/jwt/config` reste inchangé : il est partagé, et l'émetteur et la clé publique des comptes de service sont ceux du cluster.

## Objet existant modifié

La NetworkPolicy `openbao` (`openbao/openbao.yaml` de la 08) gagne une entrée `from`, sur le port 8200 déjà listé :

```yaml
    # ADR 0008 (Argo, évaluation) : l'attesteur signe avec la clé Transit argo-provenance (rôle JWT argo-attesteur,
    # compte de service attesteur:attesteur) ; pods de l'espace attesteur portant l'étiquette app=attesteur seulement
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: attesteur
      podSelector:
        matchLabels:
          app: attesteur
```

C'est la forme des entrées `tsa` et `scan`. La sortie d'OpenBao reste `egress: []`.

## Non tranché

- **Identifiant Zot de l'attesteur** (`-registre-auth`) : Secret monté, ou lu dans OpenBao comme celui du job d'horodatage (rôle JWT `horodatage`). Dans le second cas, la politique `argo-attesteur` gagnerait une lecture, et l'attesteur un client de plus.
