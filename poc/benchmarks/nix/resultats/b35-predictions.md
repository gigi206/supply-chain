# Jalon B35 : la chaîne Rust sans graine dans le cache signé (prédictions)

Écrites le 28/11/2026, avant toute publication. Accords du propriétaire :
- « ok » à la liste des suites de B33, dont « la mise de la chaîne Rust dans le cache signé » ;
- « Ce qui entre en sortie », pour la portée de la règle de B29 : les binaires de test des sources restent ([b34.md](b34.md)) ;
- « Je libère /home », en réponse au manque de place. La publication réelle attend que la place soit faite (plancher plus bas).

**Ordre retenu :**
1. la chaîne dans le cache (B35) ;
2. un passage de référence, qui substitue la chaîne depuis le cache et écrit la provenance de l'image (modèle de B17) ;
3. la publication de ses sorties et de la provenance signée ;
4. le pod, question à part après lecture de l'admission du cluster et de Zot.

## Ce qui est publié

- **Sorties racines :** `rustc196` (`hjad2d03…-rustc-wrapper-1.96.1`) et `cargo196` (`5y1p4vcx…-cargo-1.96.1`) de [b34/flake.nix](../b34/flake.nix). On publie leur **fermeture de construction**, sources comprises, comme en B20 : de mrustc et de la source 1.90 jusqu'à 1.96.1, avec LLVM 21 et clang.
- **Mesuré avant (lecture seule) :**
  - 1 342 dérivations ; 1 908 sorties, dont 663 valides dans le store de banc `nix-b25`.
  - Les 1 245 sorties absentes de ce store sont toutes dans `cache-openbao`, à **4 près** : les sources nettoyées de rustc 1.91.1 à 1.94.1 (`qhlx0aqq…`, `77lm2f8f…`, `xmk5g81f…`, `6dlyrc72…`), retirées en B32 pour faire de la place. Ce sont des dérivations adressées par leurs entrées : on les refait à l'identique avant de publier.
  - **155 chemins valides ne sont pas encore dans le cache,** pour 27,1 G de NAR non compressés. Les plus gros sont les sources nettoyées 1.90, 1.95 et 1.96 (2,3 à 3,5 G chacune) et `clang-21.1.8-debug` (2,9 G).
- **Pas de provenance pour la chaîne.** Elle a été construite dans un store d'itération (`nix-b25`), sans passage de référence. B20 s'interdisait de publier depuis un store d'itération, mais refaire la chaîne dans un store neuf coûterait environ 6 h et plus de place que le disque n'en a. Cet écart est voulu et sera écrit dans les résultats. Les sorties publiées sont celles qu'ont construites et journalisées B26, B31 et B32.

## Outil

[b35-publier.sh](../b35-publier.sh) reprend [b20-publier.sh](../b20-publier.sh), étapes S1 à S12, avec quatre écarts :
1. les attributs, le flake et le store source sont des paramètres ;
2. le script refuse de tourner sur un arbre non propre, ou s'il diffère de sa version au commit ;
3. **les NAR sont déplacés** de la préparation vers le cache, et non copiés, pour ne pas occuper deux fois la place ;
4. la provenance est facultative.

Il ne copie que les chemins valides absents du cache (`nix copy --no-recursive`). Il s'arrête sur une liste vide : `nix path-info` sans argument évalue le flake du dossier courant, une erreur refaite pendant l'estimation de B35, qui n'a rien construit. Il compte aussi les sorties absentes, puisque `nix-store -qR --include-outputs` ne liste que les valides (constat de B34).

[b35-banc.sh](../b35-banc.sh) est la copie de [b20-banc.sh](../b20-banc.sh) : un OpenBao 2.7.2 jetable, avec une copie de `cache-openbao` par liens physiques. Il publie `sourceMrustc190` (`x3if7hxq…-mrustc-0.12.0-a822472b`, absent du cache), une petite fermeture qui exerce le mécanisme sans recompresser 27 G.

## Plancher de place

La publication réelle ne démarre qu'avec **au moins 40 G libres** sur `/home`. Il faut compter les 4 sources refaites (environ 13 G non compressés dans `nix-b25`), la préparation compressée (estimée entre 6 et 12 G) et la garde à 8 G. Une fois publiées, les 4 sources refaites pourront être retirées de `nix-b25` par `nix store delete` sur leurs chemins nommés.

## Prédictions

| N° | Prédiction |
|---|---|
| H1 | **Banc :** `sourceMrustc190` est publié sur le banc, sans aucune ligne KO. Les narinfo existants sont inchangés, la substitution dans un store vierge réussit et le témoin avec l'ancienne clé est refusé. Le cache réel reste inchangé |
| H2 | Les 4 sources nettoyées 1.91 à 1.94 sont refaites avec **les mêmes chemins** que ceux attendus par les dérivations de la chaîne (adresse par les entrées), sans rien reconstruire d'autre |
| H3 | **Réel :** 159 narinfo neufs (155 + 4), signés par `supply-chain-nix-1` en lots, compressés en zstd. La préparation fait entre 6 et 12 G |
| H4 | Les narinfo existants sont inchangés. `nix store verify --all` du cache donne le code 0 et 0 chemin non fiable |
| H5 | La substitution de `rustc196` et `cargo196` dans un store vierge, depuis le cache seul, réussit, avec les mêmes NarHash que dans `nix-b25`. Le témoin avec la clé détruite `poc-nix-cache-1` est refusé |
| H6 | Audit : les empreintes des 159 narinfo sont en clair et égales à la préparation. Loki voit les signatures du jeton `token-nix-b35-cache` |
| H7 | Un store vide, avec le seul `cache-openbao` comme substitut : `nix build --dry-run` de `rustc196` et `cargo196` n'a **aucune** dérivation à construire, et tout est téléchargé |

## Additif du 28/11/2026 (avant la publication réelle)

Le propriétaire a répondu « C'est fait » à « Préviens-moi quand /home aura au moins 40 G libres ». Mesuré à 23:02:51Z : **26 G libres**, pas 40. Plutôt que d'attendre, la publication est découpée pour tenir dans cette place :
- **Passage A :** `ATTRS_PUBLIES="rustc196 cargo196"`, soit les 155 chemins valides absents du cache, sans refaire les 4 sources. Il est lancé en unité systemd, sous la garde de disque à 8 G. La place nécessaire est la préparation compressée, de 6 à 12 G.
- **Passage B, pour chaque source 1.91.1 à 1.94.1, l'une après l'autre :**
  1. la reconstruire dans `nix-b25`, environ 3,4 G ;
  2. la publier seule (`ATTRS_PUBLIES=rustc19X.unwrapped.src`, un narinfo neuf) ;
  3. la retirer de `nix-b25` par `nix store delete` sur son chemin nommé.
- **H3 devient :** 155 narinfo neufs au passage A, puis 1 par source au passage B, soit 159 au total. Les autres prédictions sont inchangées ; H4 à H6 valent pour chaque passage.
- Entre la fin du passage A et la fin du passage B, la fermeture de construction de la chaîne dans le cache est incomplète : elle manque de ces 4 sources.
