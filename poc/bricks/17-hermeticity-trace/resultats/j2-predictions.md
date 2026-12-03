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
