# Jalon B13 : première signature par la clé supply-chain-nix-1 du cluster, prédictions (écrites à 2026-11-26T23:07:31Z, avant passage)

**Choix du propriétaire**, mot pour mot : « Jeton fils ponctuel », en réponse à « Quelle identité pour signer le cache avec la nouvelle clé ? ».

**Méthode.** Script [`b13-signer.sh`](../b13-signer.sh), un seul passage.
- **Écritures sur le cluster** :
  - un jeton fils de la racine (`nix-signature` seule, sans `default`, 15 min non renouvelable au-delà, nom `nix-b13`) ;
  - les signatures ;
  - la révocation du jeton par lui-même.
- **Accès** : la signature passe par `kubectl port-forward`, avec un certificat vérifié pour `openbao.openbao.svc.cluster.local`.
- **Données** : le cache de B8 n'est **pas** modifié. Une copie sans signature (NAR par liens physiques) est signée dans `~/.cache/supply-chain-poc/nix-cache/cache-openbao`, qui ne portera que `supply-chain-nix-1`.
- **Ancienne clé** : la clé fichier `poc-nix-cache-1` n'est pas touchée. Son retrait sera une décision à part.

| N° | Contrôle | Prédiction |
|---|---|---|
| S1 | Préconditions | OpenBao descellé ; la clé publique du cluster est égale à `cache/cle-publique-openbao.txt` ; destination absente |
| S2 | Jeton fils | Reçu ; le signataire lit la clé publique archivée |
| S3 | Signature de 2 382 narinfo par lots de 250 | 10 requêtes, signatures `vault:v1` de 64 octets |
| S4 | OpenSSL | 2 382 vérifiées, témoin altéré refusé |
| S5 | `nix store verify --all` | Clé `supply-chain-nix-1` seule : code 0, 0 `untrusted`, 0 modifié. Clé `poc-nix-cache-1` seule : code non nul, **1 034** `untrusted` (les narinfo sans `CA:`) |
| S6 | Substitution de `go-1.26.10` (fermeture) dans un store vierge, clé `supply-chain-nix-1` seule | Réussie, NarHash `sha256-1ZTqqPzXOyZtAveF3wfO1qxCvfWcvwRuvo0DUBzpMyY=` (celui de B7) |
| S7 | Révocation de soi, puis signature | 204, puis 403 |
| S8 | Audit du cluster (fichier) | Jeton `token-nix-b13`, `nix-signature` seule, 900 s. Signatures réussies : `token-nix-b13 10`. Refus : `token-nix-b13 1` (après révocation). Les 2 382 entrées des lots sont **en clair**, égales aux empreintes du cache |
| S9 | Loki, dans l'heure | `token-nix-b13 10` |
| S10 | Cache de B8 | Inchangé |
