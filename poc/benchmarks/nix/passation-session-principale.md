# Passation vers la session principale : ce que la session Nix a changé hors de Nix

Écrite le 27/11/2026, sur la branche `claude/nix-flake-s3-cache-b7dd5c` (worktree tiers, dédié à Nix), à la demande du propriétaire (« on s'en tient à nix »).

La base commune avec `claude/focused-fermi-ul5y20` est `fa1a24be`. Rien n'est poussé, et rien n'est fusionné dans la branche principale. La façon de reprendre ces changements revient au propriétaire.

## 1. En service, mais absent de la branche principale

Les deux changements ci-dessous tournent sur sc-stockage. Leurs fichiers n'existent que sur cette branche, et un redéploiement de la 19 ou de la 19b depuis la branche principale **les retire sans bruit**.

| Changement | En service | Branche principale | Fichiers ici | Commits |
|---|---|---|---|---|
| Limite de Loki relevée à `max_line_size: 960KB` (983 040 octets), sans troncature | depuis le 27/11 à 16:14:33Z (sauvegarde `/etc/loki/loki.yaml.avant-b20-20261127T161434Z`) | `loki.yaml` sans la ligne, donc 256KB par défaut (sha `c334d85d` contre `bf8efb00` ici) | `19b-journalisation/config/loki.yaml` ; étapes `ligne_longue` et `pertes_ligne` de `journalisation.sh` | `78c73c5a`, `4f09d814` |
| Alerte `LignesPerdues` : `sum by (reason) (increase(loki_write_dropped_entries_total{job="alloy"}[10m])) > 0`, sans `for`, `severite: critique` | depuis le 27/11 à 17:16:32Z, Prometheus redémarré, 18 règles `ok` | `alertes.yml` sha `a2d66710`, sans la règle (`47c26908` ici) | `19-observabilite/config/regles/alertes.yml` et `alertes-tests.yml` | `69477cb9`, `2a170693`, `627b53af` |

**Pourquoi ces changements :**
- **La limite :** en B20, la signature d'une provenance de 224 Ko produit deux lignes d'audit d'OpenBao de 300 Ko, avec le PAE en clair (`audit_non_hmac_request_keys=input` sur `nix-transit/`). Loki les refusait (« max entry size '262144' bytes exceeded »).
- **Le détail** est dans [resultats/b20.md](resultats/b20.md) et [resultats/b20-loki-predictions.md](resultats/b20-loki-predictions.md).

**Effets d'un retour en arrière :**
- **Limite de Loki :** à 256KB, la signature d'une provenance de plus d'environ 195 Ko est de nouveau perdue pour Loki (au rapport mesuré : 224 Ko de provenance pour une ligne de 300 Ko). Le fichier d'audit d'OpenBao la garde quand même.
- **Alerte :** sans `LignesPerdues`, plus aucune alerte ne couvre les lignes refusées par Loki. `LokiInjoignable` ne voit que l'absence totale de réponses 2xx.

**Ce que couvre `LignesPerdues` :**
- **Couvert :** toute ligne refusée par Loki, quelle que soit sa source. Le refus est compté par l'Alloy de sc-stockage, dernier envoi vers Loki, y compris pour ce qu'il relaie.
- **Non couvert :** une perte dans les Alloy de sc-confiance et de sc-build, avant le relais, car Prometheus ne les collecte pas.
- **Surestimation :** elle compte tout le lot refusé. Le banc local a compté 11 entrées pour 1 perdue.
- **Déclenchement :** elle n'a jamais sonné sur le vrai trajet. Seuls les tests promtool et le banc local ([resultats/b20-perte-banc.log](resultats/b20-perte-banc.log)) l'ont exercée.
- **En production :** OpenBao sera hors du cluster. Son audit ne sera couvert que si Prometheus collecte le collecteur qui écrit en dernier dans Loki.

## 2. Dans l'OpenBao du cluster (état, pas de fichier de configuration)

Ces objets sont posés par les scripts de cette branche, chacun sur un accord nommé du propriétaire, et lus à chaque publication du cache Nix :

| Objet | Posé par | Quand |
|---|---|---|
| Moteur Transit `nix-transit/`, avec `audit_non_hmac_request_keys=input` sur ce seul moteur | `b12-openbao.sh pose` | 26/11 (B12) |
| Clé `nix-transit/keys/cache` (ed25519, `exportable=false`), nom public `supply-chain-nix-1` | idem | idem |
| Politique `nix-signature` | idem | idem |
| Clé `nix-transit/keys/attestation` (ed25519, `exportable=false`), nom public `supply-chain-attestation-1`, et politique `nix-attestation` | `b16-openbao.sh` | 27/11 (B16) |

**Rejeu de zéro de l'OpenBao :**
- Ces clés ne sont pas exportables. Un rejeu les détruit, et le cache `~/.cache/supply-chain-poc/nix-cache/cache-openbao` (3 302 narinfo et 2 attestations) ne peut alors plus être vérifié avec une clé recréée.
- Il faudrait reposer les objets (`b12-openbao.sh`, `b16-openbao.sh`), puis re-signer tout le cache.
- La perte reste acceptable en démo, mais elle est à prévoir.

**Ce que la session Nix fait encore sur le cluster :** des signatures par `kubectl port-forward` vers `openbao-0`, avec des jetons fils de 15 min qui se révoquent eux-mêmes. Cela ajoute des lignes à l'audit, sans aucune autre écriture d'état.

## 3. Autres fichiers partagés modifiés

- **`mise.toml` et `mise.lock` :** ajout de `aqua:versity/versitygw` 1.11.0, le S3 d'essai local du banc B9.
- **`tools/secrets-depot.sh` :** motifs des secrets des bancs Nix (clés du cache, S3 d'essai, jetons des OpenBao jetables et du cluster).

## 4. Ce que la session Nix ne fera plus

À partir du 27/11 au soir :
- aucun changement de la 19, de la 19b ni de la configuration des VM depuis ce worktree ;
- aucun incident simulé sur le vrai trajet. L'envoi réel prévu ([b20-perte-simulee.sh](b20-perte-simulee.sh)) est abandonné et n'a jamais été lancé.

L'usage du cluster se limite à la signature par `nix-transit/`, sans changement structurant.

## 5. Réserve sur le cache publié (ajoutée le 28/11/2026)

Le Node 24.22.3 publié dans `cache-openbao` (B15, B20) porte 3 modules wasm compilés en amont, d'après [resultats/b25.md](resultats/b25.md). Le propriétaire a décidé le 28/11 : « Oui tout wasm ». Ce Node ne vaut donc plus « entièrement compilé par Nix ». Rien n'a été retiré du cache.
