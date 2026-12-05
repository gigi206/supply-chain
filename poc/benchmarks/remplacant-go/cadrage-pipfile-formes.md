# Formes d'entrée de Pipfile.lock : cadrage et prédictions

Écrit le 2026-12-05, avant tout code. Décision du propriétaire : « Oui pipfile d'abord » (relevé à 09:58:18Z), en réponse à
une question sur le constat noté dans [verdicts-local-racine.md](verdicts-local-racine.md) : une entrée `{"file": "https://…"}`
devient un paquet interne.

## Ce qui est mesuré avant code

**Le lecteur** (`pipfile` dans `internal/lockfiles/beyond_hermeto.go`, repris de l'oracle `au_dela.py` l. 190-206) a trois
branches :
- `git` donne une entrée git ;
- `version` donne une entrée de registre par empreinte ;
- **toute autre forme** donne une entrée `local`, avec `path` pour URL s'il existe, sinon sans URL.

**Ce qu'écrit pipenv** : lu sur `main` (version 2026.12.4) par un sous-agent, dans `clean_resolved_dep`
(`pipenv/utils/dependencies.py`) et `LockedRequirement` (`pipenv/resolver/schema.py`). Non exécuté.
- **VCS** : une clé par système (`git`, `hg`, `svn`, `bzr`), avec `ref`.
- **`path`** : un chemin local, tiré du `Pipfile`.
- **`file`** : une URL `http` ou `https` (archive distante). Une URL `file://` y est réécrite en chemin relatif au projet.
- **`version`** : écrite seulement si l'entrée n'est ni VCS ni `file`/`path`.
- **`hashes`** : écrites quel que soit le genre, donc aussi pour `file`.
- Une entrée peut porter à la fois `file` et `path` (cas `file://` et `path`, lu dans le code, non mesuré).

**Banc** [banc/pipfile_formes.sh](banc/pipfile_formes.sh), projets de [banc/pipfile_formes.py](banc/pipfile_formes.py) :
- Binaire `ab0bdc70`, construit depuis `c1b3484a`.
- Sorties : [resultats/pipfile-formes-ref.txt](resultats/pipfile-formes-ref.txt) de 10:06:54Z à 10:07:01Z, et le relevé
  détaillé [resultats/pipfile-formes-avant.txt](resultats/pipfile-formes-avant.txt), de 10:01:23Z à 10:01:30Z.

Ce qui en sort :
- **Composant interne, code 0** : ces formes deviennent toutes une entrée `local` sans URL, et le SBOM les marque
  `supply-chain:internal` :
  - `file` en `https`, avec ou sans `hashes`, en `http`, en chemin relatif, en `file://` ;
  - `hg` avec `ref` ;
  - `{}`, `markers` seul et `index` seul.

  Rien n'est téléchargé ni vérifié, même quand le verrou donne une empreinte. Pour une archive réelle
  (`cfgv-3.5.0.tar.gz` de files.pythonhosted.org, avec son sha256), le `bom.json` déclare un paquet interne, et la fermeture
  ne contient aucun fichier.
- **`file` et `path` ensemble** : l'entrée est `local`, de chemin `path` ; `file` est ignoré.
- **Témoins** :
  - `version` est lu en registre ; le fetch hors réseau échoue (code 1).
  - `path` (dans `default` comme dans `develop`) est `local`, code 0.
  - `git` est refusé au fetch, « URL outside the reviewed list » (code 2).
  - `git` sans `ref` est refusé au fetch, « git dependency without a commit » (code 2).
- **Hermeto 0.64.0** ne lit pas Pipfile, et la façade ne sert pas `pipfile`.
- **Corpus** :
  - Le seul `Pipfile.lock` des corpus (py-pipenv) ne porte que des entrées `version` (91 entrées, comptées dans les deux sections).
  - L'inventaire local du 04/12 n'en trouve aucune entrée `local`.
  - Les 60 altérations de ce verrou dans le banc des lecteurs (même suite aléatoire,
    [banc/alterations_pipfile.py](banc/alterations_pipfile.py),
    [resultats/pipfile-alterations.txt](resultats/pipfile-alterations.txt)) : **aucune** ne porte une entrée hors des
    formes `git`, `version` et `path` seul.

**Ce que cela donne aujourd'hui** : une archive distante, ou un autre VCS, est déclarée comme un paquet interne. La
fermeture ne la contient pas, et la construction ira la chercher ailleurs ou échouera. L'empreinte du verrou n'est jamais
vérifiée.

## Règle proposée

Elle porte sur la seule branche « toute autre forme » du lecteur. Les branches `git` et `version` restent intactes.

1. **Fermer la branche** : une entrée n'est `local` que si elle porte `path` (une chaîne) et pas `file`.
   - Toute autre forme est refusée à la lecture : « Pipfile.lock: unexpected form for <nom>: <clés> ».
   - Cela couvre `hg`, `svn`, `bzr`, `{}`, `markers` ou `index` seuls, `file` avec `path`, et `path` qui n'est pas une
     chaîne.
   - Le chemin `path` reste contrôlé par `checkLocal` (chapitre local).
2. **Servir `file`** par les genres existants, comme pip, poetry et uv, sans code de téléchargement neuf :
   - **URL `http` ou `https` avec un hôte** : entrée `url`, avec ses `hashes`. Elle est téléchargée et vérifiée par le chemin
     existant (`pypi` dans `sources.go`). Sans `hashes`, elle prend le motif « no digest in the lockfile ».
   - **Autre valeur** : entrée `file`, avec ses `hashes`. `checkFile` la confine, contrôle qu'elle existe et vérifie
     l'empreinte. Ce contrôle ne filtre pas par type (`before.go` l. 136).
     - Un `file://` ou un chemin absolu y est refusé : « plain relative form ».
   - **Plusieurs valeurs du même algorithme** : refus à la lecture, « Pipfile.lock: several digests for <nom> », comme le
     lecteur pip pour une URL. `checkFile` les exigerait toutes, alors que le téléchargement en admet une : le refus évite ces
     deux sens.
   - L'entrée garde les propriétés de sa section (`dev` pour `develop`), comme les entrées `git` et `version`.
3. **Effet d'un refus** : il refuse toute la lecture.

**Choix de session, à valider par le propriétaire** :
- Une forme inconnue est refusée, au lieu d'être déclarée interne.
- `file` est servi, au lieu d'être refusé. Le point 1 suffirait à fermer le constat, et le point 2 est le plus large.
- Plusieurs empreintes d'un même algorithme sont refusées.

**Hors de ce chapitre**, constat à part : une entrée `path` de `develop` perd la propriété `dev`. L'oracle fait de même.

## Prédictions

| N° | Prédiction |
|---|---|
| F1 | Témoins `version`, `path`, `path-dev`, `git`, `git-sans-ref` : `read.json` identique (`cmp`) à la référence `ab0bdc70`, mêmes codes de lecture et de fetch, `bom.json` identique quand il existe |
| F2 | `hg`, `vide`, `markers`, `index`, `file-et-path` : refus à la lecture, « unexpected form ». `file-double` : refus à la lecture, « several digests ». Aucun `bom.json` |
| F3 | `file-https` (example.org, hors réseau) : entrée `url`, refusée au fetch, « URL outside the reviewed list », sans marque interne. `file-https-nu` : entrée `url`, refusée, « no digest in the lockfile », sans marque interne |
| F4 | `file-relatif` : entrée `file`, code 0, sans marque interne. `file-relatif-faux` : refus, « digest mismatch ». `file-fileurl` : refus, « plain relative form ». Aucun `bom.json` pour les deux refus |
| F5 | Réseau réel : `file-pypi` donne le code 0 ; `closure.json` contient `pip/cfgv-3.5.0.tar.gz` de sha256 `d5b10343…`, sans marque interne. `file-pypi-faux` : refus au fetch, « digest mismatch », aucun fichier `pip/` |
| F6 | Tests Go : un nouveau test vérifie chaque forme du lecteur. **Un test existant est retouché** : `TestLocalEntriesConfined` admettait une entrée Pipfile `{"editable": true}` sans chemin, qui est désormais refusée. Les autres tests passent sans retouche |
| F7 | Rejeu final : aucun KO. Lecteurs à 432 sur 432, altérations sans écart (aucune n'est touchée), pièce R à 43 sur 43, bancs `chemins_file.sh`, `file_racine.sh` et `local_racine.sh` inchangés (`local_racine.sh` n'écrit que `path`) |

`file-http` est mesuré sans prédiction : le lecteur pip admet déjà `http`, et ce que le réseau de closure en fait n'est pas
cadré ici.

## Limites connues avant code

- **Lecture seule** : le format est lu sur `main` de pipenv (2026.12.4) par un sous-agent, non exécuté. pipenv n'est pas
  installé.
- **Verrous écrits à la main**, sauf l'URL et le sha256 de `cfgv`, relevés dans la fermeture py-pipenv du rejeu « final ».
- **Façade** : elle ne sert pas `pipfile`.
- **Oracle** : il garde l'ancien comportement ; l'écart est voulu.
- **Textes à corriger** : le README et [verdicts-local-racine.md](verdicts-local-racine.md) disent qu'une entrée Pipfile
  sans chemin est écartée du contrôle des entrées `local`. Elle sera désormais refusée plus tôt, à la lecture.
