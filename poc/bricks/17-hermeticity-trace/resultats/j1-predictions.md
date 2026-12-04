# Brique 17, J1 : prédictions (écrites avant le passage)

Accord : « Lance J1 (Recommandé) », réponse du propriétaire à 2026-12-03T20:15:54Z, sur la question « Je lance J1 de la 17, le relevé à distance en lecture seule (santé de Tetragon, sa doc sur Kata, le prédicat runtime-trace d'in-toto, le noyau invité de Kata 4.3.1) ? ». Prédictions écrites avant l'accord, inchangées. J1 sort vers deux hôtes : `api.securityscorecards.dev` et `api.github.com`. **`gh` sert les identifiants enregistrés du propriétaire** (trousseau) : les requêtes partent sous son compte GitHub, sans `GITHUB_TOKEN` dans l'environnement. Rien ne sera installé ni exécuté depuis l'extérieur : seuls des textes de réponse d'API seront lus. J1 ne mesure pas ce que Tetragon voit sous Kata.

Script : [`j1-releve.sh`](../j1-releve.sh), qui reprend la fonction `sante()` de celui de la [13b](../../13b-ort-scancode/j1-releve.sh), écrit après l'accord et commité avant le passage. Les réponses brutes resteront sous `~/.cache` (hors git), puis seront effacées. Les journaux ne contiendront aucun identifiant de personne : auteurs et fusionneurs comptés, pas nommés.

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | Tetragon (`cilium/tetragon`) a publié une release dans les 3 derniers mois | haute | `j1-tetragon.log` |
| P2 | L'API Scorecard rend « n/d » pour Tetragon (doc 00, ligne 378) | moyenne | `j1-tetragon.log` |
| P3 | Tetragon a un SECURITY.md (à la racine ou sous `.github/`) | moyenne | `j1-tetragon.log` |
| P4 | Le compte humain le plus actif fait moins de la moitié des commits des 90 derniers jours | basse | `j1-tetragon.log` |
| P5 | La documentation de Tetragon, à la dernière étiquette, ne décrit pas l'observation des processus dans une VM Kata ou gVisor | basse | `j1-tetragon.log` |
| P6 | Le dépôt `in-toto/attestation` contient un prédicat `runtime-trace`, en version 0.x | moyenne | `j1-intoto.log` |
| P7 | Ni la spécification du prédicat ni la documentation de Tetragon ne nomment un producteur de `runtime-trace` à partir de Tetragon : le convertisseur serait à écrire | basse | `j1-intoto.log`, `j1-tetragon.log` |
| P8 | La configuration du noyau invité de Kata 4.3.1 active eBPF (`CONFIG_BPF_SYSCALL=y`) mais pas BTF (`CONFIG_DEBUG_INFO_BTF`) | basse | `j1-kata.log` |

**P5, P7 et P8 comptent le plus** pour les points 2 et 4 du cadrage. Aucune ne mesure ce que Tetragon voit réellement : c'est l'objet d'un jalon suivant, avec installation, sur accord.

## Résultats (passage du 03/12/2026, 20:16:45Z à 20:17:52Z)

Journaux : [`j1-tetragon.log`](j1-tetragon.log), [`j1-intoto.log`](j1-intoto.log), [`j1-kata.log`](j1-kata.log). D'un trait, sans reprise ni complément. Requêtes parties sous le compte GitHub du propriétaire (identifiants enregistrés de `gh`).

| # | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue** | Tetragon v1.8.0 du 30/10/2026 ; 4 releases en un an, aucune préversion |
| P2 | **Tenue** | Scorecard « n/d » |
| P3 | **Tenue** | `SECURITY.md` à la racine ; 3 avis publiés en un an |
| P4 | **Tenue** | 702 commits en 90 jours, 36 comptes humains, le plus actif à 15 % ; 8 comptes de fusion sur les 100 dernières PR, le premier à 34 |
| P5 | **Tenue** | 87 pages sous `docs/` à v1.8.0 : aucune ne cite Kata ni gVisor. Les 6 lignes qui citent une machine virtuelle parlent de faire tourner Tetragon dans une VM locale (Lima, UTM, Docker Desktop), pas d'observer une VM invitée |
| P6 | **Tenue** | `spec/predicates/runtime-trace.md` : « Type URI: https://in-toto.io/attestation/runtime-trace/v0.2 », « Version: 0.2.0 » ; aucun champ marqué `REQUIRED` *(corrigé par J8, 04/12/2026 : sept champs sont marqués `_required_`, en minuscules, ce que cette recherche ne voyait pas)* |
| P7 | **En partie** | Aucune ligne des docs de Tetragon ne cite in-toto, `runtime-trace` ni une attestation. La spécification ne nomme aucun outil producteur, mais **son exemple prend Tetragon comme moniteur** (ligne 241 : `"type": "https://github.com/cilium/tetragon/v0.8.4"`). Ligne 211, lue seule et coupée : « […] using eBPF cannot pause the build process before the file is actually used » ; *lecture de la session* : le sujet de la phrase serait un moniteur à eBPF. Lecture de la session : le convertisseur des événements de Tetragon vers le prédicat reste à écrire |
| P8 | **Tenue, sur les fragments lus** | Kata 4.3.1 (étiquette `03cf2ec06a5d` du 21/10/2026), noyau invité v6.18.56. Fragments `common/` : `CONFIG_BPF_SYSCALL=y`, `CONFIG_CGROUP_BPF=y`, `CONFIG_HAVE_EBPF_JIT=y`. Aucune ligne BTF dans `common/` (27 fichiers) ni `x86_64/` (13 fichiers). Les dossiers `build-type/` et `debug/` ne sont pas lus. Le motif ne cherchait que BPF et BTF : **P8 ne juge pas « un agent dans l'invité »** |

**Défaut du script** : la ligne « fichiers de fragments dont le nom cite bpf ou btf : 1 » compte aussi `kata-lignes.txt`, écrit par l'étape `tetragon` dans le même cache. Ce « 1 » ne désigne aucun fragment ; il vient de la ligne de la FAQ de Tetragon sur le BTF de Docker Desktop.

**Santé, comptée (aucun nom)** : licence Apache-2.0 ; archives de release accompagnées de sommes `.sha256sum` (8), sans signature ni provenance parmi les pièces de release ; signatures des images non lues ; employeurs non établis.

**Ce que J1 ne ferme pas** : aucun des 8 points du cadrage. Le verdict de Tetragon au doc 04 reste une décision du propriétaire. Ce que Tetragon voit sous Kata n'est pas mesuré.

## Écarts et compléments après relecture du conseiller (2026-12-03T20:21:39Z)

- **Écart de périmètre** : le cadrage annonçait la lecture des signatures des images et du chart de Tetragon ; le script n'a lu que les pièces de release. Le critère du doc 04 (§1) parle de releases signées « vérifiées sur les images OCI ». Non complété : cette vérification revient à l'étape d'installation, sur accord.
- **Lecture hors liste, locale, sans réseau (écart annoncé)** : configuration du noyau invité dans l'archive `kata-static-4.3.1-amd64.tar.zst` du cache de la 08 (sha256 `1463a2b86845f4d3…`), lue par `tar -xO` sans rien extraire sur disque. Le PoC pose `vmlinux-6.18.56-208` ([`kata.sh`](../../08-trust-plane/kata.sh), lignes 54 et 55). Sa configuration `config-6.18.56-208` : `CONFIG_BPF_SYSCALL=y`, **`# CONFIG_KPROBES is not set`, `# CONFIG_FTRACE is not set`, aucune ligne `CONFIG_DEBUG_INFO_BTF`**. Le noyau `config-6.18.56-208-debug`, livré dans la même archive mais non posé, a `CONFIG_DEBUG_INFO_BTF=y`, `CONFIG_KPROBES=y`, `CONFIG_FTRACE=y`, `CONFIG_TRACEPOINTS=y`, `CONFIG_BPF_EVENTS=y`. *Lecture de la session, non vérifiée dans la documentation de Tetragon* : un agent comme Tetragon dans l'invité ne tournerait pas sur le noyau posé ; il faudrait au moins le noyau `-debug`, ce qui change la configuration de Kata.
