# Brique 17, J2 : prédictions (écrites avant la question)

Objet : lire, dans la documentation de Tetragon à l'étiquette v1.8.0, ce qu'il demande au noyau. La faisabilité de l'option retenue au point 2 en dépend (« Processus dans l'invité », réponse du propriétaire à 2026-12-03T20:41:58Z) : le noyau invité posé par le PoC (`vmlinux-6.18.56-208`) a `CONFIG_BPF_SYSCALL=y`, mais ni kprobes, ni ftrace, ni BTF (lecture locale de J1).

Accord : « Lance J2 (Recommandé) », réponse du propriétaire à 2026-12-03T20:50:44Z. Prédictions écrites et commitées avant la question, inchangées ; script [`j2-releve.sh`](../j2-releve.sh) écrit après l'accord et commité avant le passage. Avant l'accord, J2 attendait un accord nommé. Il sortirait vers un seul hôte, `api.github.com`. **`gh` sert les identifiants enregistrés du propriétaire** (trousseau) : les requêtes partiraient sous son compte GitHub, sans `GITHUB_TOKEN` dans l'environnement. Rien ne serait installé ni exécuté depuis l'extérieur : seuls des textes seraient lus. Le script serait écrit après l'accord et commité avant le passage, comme à J1. J2 ne mesure pas ce que Tetragon voit dans une VM Kata.

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | La documentation de Tetragon à v1.8.0 cite BTF comme prérequis du noyau, ou un moyen de s'en passer (fichier BTF fourni à part) | haute | `j2-tetragon.log` |
| P2 | Elle donne une version minimale du noyau | moyenne | `j2-tetragon.log` |
| P3 | Elle cite les kprobes (sondes ou options du noyau) comme nécessaires à une partie des politiques de trace | moyenne | `j2-tetragon.log` |
| P4 | Elle cite au moins une option `CONFIG_` du noyau par son nom | basse | `j2-tetragon.log` |
| P5 | Les événements d'exécution de processus (`process_exec`) ne sont pas décrits comme dépendant des kprobes | basse | `j2-tetragon.log` |

**P1 et P5 comptent le plus** : si BTF est exigé sans moyen de s'en passer, le noyau invité posé est exclu, et seul le noyau `-debug` (lu à J1, non posé) resterait, au prix de deux changements de configuration de `sc-build`. Aucune prédiction ne tranche la place de l'agent dans le pod Kata, ni ce qu'il verrait : c'est l'objet d'un essai, avec installation, sur accord.

## Résultats (passage du 03/12/2026, 20:51:18Z à 20:51:54Z)

Journaux : [`j2-tetragon.log`](j2-tetragon.log) (passage d'un trait, sans reprise), et [`j2-tetragon-installation.log`](j2-tetragon-installation.log). Le second est un **complément local, sans requête réseau** (20:52:05Z) : il reprend du cache du passage les lignes retenues des pages `installation/`, que le journal ne montrait pas (12 extraits par motif). Le cache est ensuite effacé. **Les URL des deux journaux sont masquées après coup** (« [lien masqué] », 5 lignes) : deux d'entre elles citaient l'adresse électronique et le domaine personnel de tiers. Requêtes parties sous le compte GitHub du propriétaire (identifiants enregistrés de `gh`). Étiquette v1.8.0, commit `a5a667837d4b`, 87 pages sous `docs/`.

| # | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue** | FAQ, ligne 171 : « Tetragon needs BTF ». Les moyens de s'en passer sont cités (lignes 188 à 195) : un fichier BTF d'une source externe, un fichier construit à partir des symboles de débogage du noyau (avec pahole), ou un noyau reconstruit avec `CONFIG_DEBUG_INFO_BTF=y` ; le fichier se donne par `/var/lib/tetragon/btf` ou l'option `--btf` |
| P2 | **Tenue** | FAQ, ligne 10 : « Tetragon needs Linux kernel version 4.19 or greater » |
| P3 | **Tenue** | Les kprobes sont l'un des crochets des politiques de trace (`hooks.md`, ligne 7) ; `CONFIG_BPF_KPROBE_OVERRIDE` figure à la ligne 128 de la FAQ, dans le bloc ouvert par « List of required kernel configurations » (ligne 107) |
| P4 | **Tenue** | 33 noms `CONFIG_` cités (deux, `CONFIG_FLAG_*`, ne semblent pas être des options du noyau). Le bloc de la FAQ ouvert par « List of required kernel configurations » (lignes 107 à 128 ; seules les lignes qui citent un motif sont lues, les autres non) : `CONFIG_BPF`, `CONFIG_BPF_JIT`, `CONFIG_BPF_JIT_DEFAULT_ON`, `CONFIG_BPF_EVENTS`, `CONFIG_BPF_SYSCALL`, `CONFIG_HAVE_BPF_JIT`, `CONFIG_HAVE_EBPF_JIT`, `CONFIG_FTRACE_SYSCALLS`, `CONFIG_DEBUG_INFO_BTF`, `CONFIG_DEBUG_INFO_BTF_MODULES`, `CONFIG_BPF_KPROBE_OVERRIDE` ; puis des options de cgroups (lignes 131 à 142) |
| P5 | **Tenue, sur les lignes lues** | `events.md`, ligne 22 : une installation de base produit `process_exec` et `process_exit`. Aucune ligne retenue ne lie `process_exec` aux kprobes ; aucune ne dit quel crochet le produit |

**Face au noyau invité posé** (`vmlinux-6.18.56-208`, configuration lue à J1) : il n'a ni BTF, ni `CONFIG_FTRACE`. *Lecture de la session* : sans `CONFIG_FTRACE`, `CONFIG_FTRACE_SYSCALLS` ne peut pas être active, puisqu'elle en dépend dans le Kconfig du noyau. Le bloc n'est pas une porte tout-ou-rien : l'exemple de sortie de la FAQ montre `CONFIG_HAVE_BPF_JIT:n` (ligne 61), alors que l'option figure dans le bloc (ligne 119). **Le fait lu qui pèse est BTF** : exigé (ligne 171), absent du noyau posé. `CONFIG_FTRACE_SYSCALLS` reste une lecture ; seul `tetra probe` lancé dans l'invité trancherait (exécution, sur accord). Un fichier BTF externe ne comblerait que BTF. Le noyau `-debug` a BTF, kprobes, ftrace et `CONFIG_BPF_EVENTS` (J1) ; `CONFIG_FTRACE_SYSCALLS`, `CONFIG_DEBUG_INFO_BTF_MODULES` et `CONFIG_BPF_KPROBE_OVERRIDE` n'y sont pas lus. Le passer en service demanderait deux changements de configuration de `sc-build`, chacun sur accord.

**Ce que J2 ne ferme pas** : la faisabilité d'un agent dans l'invité (place de l'agent dans le pod Kata, droits, ce qu'il voit) n'est pas mesurée ; les points 3 à 8 restent ouverts.

**Contrôle des tiers dans les journaux de J1 (13b et 17), après J2** : 21 adresses relevées par le motif des adresses électroniques et des URL. Aucune adresse électronique, aucun domaine personnel. On ne trouve que des URL d'API, de projets et d'organisations (Scorecard, ClearlyDefined, in-toto, kernel.org, python.org, rustup, `localhost`), et trois chemins `github.com/<organisation>/<projet>` (Tetragon, Lima, UTM), qui relèvent de la règle ouverte. Rien n'est masqué.

## Lecture locale hors liste, annoncée avant d'être lancée (03/12/2026, 20:56:23Z)

Archive `kata-static-4.3.1-amd64.tar.zst` du cache de la 08, empreinte revérifiée (`sha256sum -c` : OK), lue par `tar` sans extraction sur disque, sans réseau ([`j2-noyau-debug.log`](j2-noyau-debug.log)).

- **Le binaire `-debug` est livré** : `vmlinux-6.18.56-208-debug` (367 312 440 octets), avec le lien `vmlinux-debug.container`. Il n'est pas copié sur `sc-build` (manifeste de la 08).
- **Options du bloc de la FAQ, noyau posé / noyau `-debug`** :
  - BTF : absent / `y` ;
  - `CONFIG_FTRACE_SYSCALLS` : absent / `y` ;
  - `CONFIG_BPF_EVENTS` : absent / `y` ;
  - `CONFIG_BPF_JIT` : non posé / `y` ;
  - `CONFIG_BPF_JIT_DEFAULT_ON` : absent / `y` ;
  - `CONFIG_BPF`, `CONFIG_BPF_SYSCALL`, `CONFIG_HAVE_EBPF_JIT` : `y` dans les deux ;
  - `CONFIG_HAVE_BPF_JIT` : absent des deux (l'exemple de la FAQ le montre à `n`).
- **Absents des deux noyaux** : `CONFIG_DEBUG_INFO_BTF_MODULES` et `CONFIG_BPF_KPROBE_OVERRIDE`. Les modules ne sont activés dans aucun des deux (`# CONFIG_MODULES is not set`), et `CONFIG_BPF_LSM` n'est pas posé dans le `-debug`.
- **Hors du bloc**, kprobes (`CONFIG_KPROBES`, `CONFIG_KPROBE_EVENTS`) et `CONFIG_TRACEPOINTS` : absents ou non posés dans le noyau posé, `y` dans le `-debug`.

*Lectures de la session, non mesurées* :

- Sans modules, `CONFIG_DEBUG_INFO_BTF_MODULES` n'a pas d'objet.
- `CONFIG_BPF_KPROBE_OVERRIDE` sert à modifier le retour d'une fonction (application d'une politique), pas à observer.
- Le `-debug` couvre donc ce que la trace demande. Seuls `tetra probe` ou un essai dans l'invité le diraient, sur accord.
- Le passer en service reste deux changements de configuration de `sc-build`.
