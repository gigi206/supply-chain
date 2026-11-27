# Jalon B20 : publication de la fermeture de construction de B19 (prédictions)

Écrites le 27/11/2026, avant le banc et avant toute écriture sur le cluster. Accord nommé du propriétaire, mot pour mot : « Oui, sources comprises ». Il répond à « Publier la fermeture et les produits de B19 en un passage, sources comprises ? », et deux jetons fils avaient été annoncés.

## Ce qui est fait

[b20-publier.sh](../b20-publier.sh), écrit à partir de `b16-signer.sh` :

- **Ce qui est publié :** la **fermeture de construction** des trois sorties de B19 (`web`, `app`, l'image non root en Go 1.26.11), sources comprises.
  - Elle est calculée par `nix-store -qR --include-outputs` sur leurs dérivations, jamais par `--all`.
  - Elle part du store de la construction de référence `nix-b19`, jamais du store d'itération `nix-b18`.
  - Elle est copiée en zstd dans une préparation, puis débarrassée de ce que le cache a déjà.
- **Signatures :**
  - les narinfo neufs sont signés par `supply-chain-nix-1`, avec un jeton fils `nix-signature` ;
  - la provenance que la construction de B19 a écrite (`b19-provenance.enonce.json`) est signée telle quelle, octet pour octet, par `supply-chain-attestation-1`, avec un jeton fils `nix-attestation`. Son sha256 est d'abord comparé à celui noté par la construction dans `b19.log`.
- **Ajout dans `cache-openbao` :** les narinfo neufs, leurs NAR, et l'enveloppe sous `attestations/<image>.provenance.dsse.json`. Aucun fichier existant n'est réécrit.
- **Anciennes entrées :** les narinfo de B16 (`app` et image en Go 1.26.10) restent en place, faute de demande de retrait.

**Mesure préalable, sur le store de B18 :** la fermeture compte 1 252 chemins hors `.drv`, dont 917 absents du cache. Ces 917 font 3,63 Gio de NAR non compressé, et 347 d'entre eux sont à adresse de contenu. B19 ne diffère que par l'image.

**Témoin préalable des sources** ([b20-temoin-ca.log](b20-temoin-ca.log)) : une source du cache, dont le NAR est remplacé et le narinfo réécrit pour lui correspondre, est refusée par un store vierge par la voie d'un consommateur. Avec l'adresse de contenu gardée, Nix répond « ca hash mismatch ». Avec l'adresse de contenu réécrite elle aussi, il répond « claims to be content-addressed but isn't » et ignore le substitut. Le témoin intact, lui, est accepté sans signature. Sur ce dernier cas, `nix copy` plante sur une assertion interne : c'est un refus, mais par défaut de Nix.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| U1 | Banc ([b20-banc.sh](../b20-banc.sh), OpenBao jetable, copie du cache) : publication conforme sur toute la ligne | journal du banc |
| U2 | Préparation : environ 917 narinfo neufs, `app` et image compris, et `web` déjà publié en B16 | S2 |
| U3 | T0 : moins de chemins non fiables que de narinfo neufs, car les chemins `CA:` sont acceptés sans signature. T1 après signature : 0 | S2, S8 |
| U4 | Toutes les signatures de narinfo sont vérifiées par OpenSSL, et le témoin altéré est refusé | S8 |
| U5 | Enveloppe de B19 vérifiée par `b16-attester.py` et par cosign (archive de l'image) ; témoins refusés | S8 |
| U6 | Séparation des rôles et révocation : codes 403 comme en B16 | S4, S7 |
| U7 | Fusion : environ 2 385 + 917 narinfo, et les 2 385 existants inchangés | S9 |
| U8 | Un store vierge qui ne fait confiance qu'à `supply-chain-nix-1` obtient image, `app` et `web`, avec le NarHash de l'image égal à B19. Avec la seule ancienne clé, refus. `verify --all` donne 0 chemin non fiable | S10 |
| U9 | Audit : deux jetons, signatures par identité, empreintes en clair égales à celles de la préparation, et PAE égal à celui de l'énoncé. Loki voit les signatures | S11, S12 |
| U10 | Après la publication, un passage de `b17.sh` sur `b19` ne construit plus que les dérivations des trois sorties exclues de la vue (au plus une dizaine), et redonne les mêmes NarHash | passage suivant |
| U11 | Aucun jeton dans le journal ni dans l'enveloppe | K4, K5 |

## Ce qui reste hors de B20

- **Pas de retrait :** les entrées en Go 1.26.10 restent. Leur retrait, qui n'annulerait pas leurs signatures, est un choix séparé.
- **Pas de scan probant :** la base Grype de l'hôte date du 2026-11-04.
- **Pas de signature de l'image dans Zot**, et pas d'admission par le cluster.
