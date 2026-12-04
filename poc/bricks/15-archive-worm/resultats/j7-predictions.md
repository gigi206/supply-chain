# Brique 15, J7 : audit dans Grafana, puis retrait (prédictions de l'audit, écrites avant la question)

Écrites le 04/12/2026, après J6, avant toute question sur J7 et avant le script. Rien n'est accordé. **L'audit passe avant tout retrait** : les 132 lignes d'accès de J6 ne vivent que dans le pod de RGW, et le retrait les emporterait.

## Lu en local (fichiers du dépôt, pas l'état en service)

- Les journaux des pods partent vers Loki par `pods.alloy` (rôle « noeud » de la 19b : tous les fichiers de `/var/log/pods`, étiquetés `espace`, `pod`, `conteneur`). **`sc-stockage` ne porte pas ce rôle** ([`journalisation.sh`](../../19b-journalisation/journalisation.sh), ligne 262 : `commun stockage`) : les journaux des pods de ce nœud, dont la passerelle RGW, ne partiraient pas vers Loki.
- Le rôle « stockage » envoie les **Events Kubernetes de tout le cluster** (`evenements.alloy`, `source="evenements-k8s"`) et l'audit de Zot ; le rôle « commun », le journal système de chaque nœud.
- Port-forward de J6 bien arrêté : rien n'écoute sur `127.0.0.1:18080`, aucun `kubectl` en cours (vérifié après coup ; le `1` de `pgrep -f` à la fin de J6 était la commande elle-même).

## Lecture de Loki proposée (comptes seuls, jamais les corps)

Par Grafana (`/api/ds/query`), compte `auditeur` passé par `-K -`, comme la 17 ; fenêtre de J6 (20:37:41Z à 20:48:14Z).

| N° | Prédiction | Confiance |
|---|---|---|
| D1 | Aucune ligne de pod de l'espace `rook-ceph` dans Loki (`{espace="rook-ceph"}` : 0) | haute |
| D2 | Les Events de l'espace `rook-ceph` sont dans Loki (`{source="evenements-k8s"} \|= "rook-ceph"` : plus de 0) | moyenne |
| D3 | Le journal système de `sc-stockage` est dans Loki sur la fenêtre (plus de 0 ligne) | haute |

## Si D1 tient : le choix du propriétaire

L'exigence « tout consultable dans Grafana » n'est pas tenue pour J6 : ses refus et ses acceptations ne sont que dans le pod (et en comptes dans git). Voies :
1. **Étendre la collecte** : déployer `pods.alloy` sur `sc-stockage` (changement de la configuration d'Alloy sur la VM, redémarrage d'Alloy), puis **rejouer J6** (10 minutes) et compter ses lignes dans Loki. Change la répartition des rôles de la 19b (ligne 262) ; à reporter dans le rejeu.
2. **Réserve** : J6 n'est audité que par ses comptes dans git et par les Events dans Loki ; retrait ensuite.

## Précisions après relecture du conseiller (toujours avant la question)

- **Témoin du sélecteur** : la même requête sur un pod de `sc-confiance` (espace `openbao`, pod `openbao-0`, comme la 17), sur la même fenêtre, doit donner plus de 0 ; sinon un 0 pour `rook-ceph` ne prouverait rien.
- **Auteur des refus** : lignes d'accès du pod de RGW (`kubectl logs`, comptes seuls) qui portent `ecrivain` ou `administrateur`. Si elles n'en portent pas, la collecte ne donnera qu'un demi-audit (quoi, pas qui).
- **Extension proposée, si D1 tient** : poser **le seul `pods.alloy`** du rôle « noeud » sur `sc-stockage` (pas le rôle entier : chaque rôle a son `sortie.alloy` ; celui du rôle « stockage » définit déjà `loki.write "sortie"`), vérifier qu'Alloy y lit `/var/log/pods`, redémarrer Alloy. Écart à la ligne 262 de la 19b, retiré à J7 ou gardé (choix ultérieur). Sudo sur la VM.

| N° | Prédiction | Confiance |
|---|---|---|
| D0 | Témoin : `{espace="openbao", pod="openbao-0"}` a plus de 0 ligne sur la fenêtre de J6 | haute |
| D4 | Les lignes d'accès du pod de RGW portent le compte S3 (`ecrivain`, `administrateur`) | moyenne |
| D5 | Après la pose de `pods.alloy`, Alloy lit les fichiers existants depuis leur début : les lignes de la fenêtre de J6 apparaissent dans Loki, sans rejouer J6 (sinon J6 serait rejoué) | basse |
| D6 | L'envoi de l'historique des pods de `sc-stockage` ne perd aucune ligne (limite de Loki relevée à 960KB par la 19b ; alerte `LignesPerdues` muette) | moyenne |

## Résultats de l'audit (« Lis puis étends », 2026-12-04T20:58:08Z ; passage de 20:59:22Z à 21:01:30Z, complément à 21:02:05Z)

Journaux : [`lire`](j7-lire.log), [`etendre`](j7-etendre.log), [`relire`](j7-relire.log), [`complement`](j7-complement.log), par [`j7-audit.sh`](../j7-audit.sh), commité avant le passage (`ae5e479c` ; étape `complement` ajoutée et commitée avant la sienne, `7b2ee805`). Comptes seuls ; aucun corps lu dans Loki.

| N° | Tenue ? | Mesure |
|---|---|---|
| D0 | **Tenue** | Témoin `{espace="openbao", pod="openbao-0"}` : 79 lignes sur la fenêtre de J6 (le sélecteur fonctionne) |
| D1 | **Tenue** | Avant l'extension : `{espace="rook-ceph"}` : **0** ; lignes de RGW portant `ecrivain` : 0 ; refus 403 : 0 |
| D2 | **Fausse sur la fenêtre de J6, tenue sur celle de K5** | 0 Event de `rook-ceph` pendant J6 (aucun Event émis alors) ; **163** sur la fenêtre de K5 (452 Events en tout) : les Events de l'espace sont bien collectés |
| D3 | **Tenue** | Journal système de `sc-stockage` : 16 591 lignes sur la fenêtre |
| D4 | **Tenue** | Pod de RGW depuis le début de J6 : 199 lignes d'accès (dont celles de l'audit), 18 portant `ecrivain`, 49 `administrateur` ; **les 14 refus (403) portent un compte** |
| D5 | **Tenue** | `pods.alloy` posé seul sur `sc-stockage` (sha256 `a5d7f0e0…` égal au dépôt, validation acceptée, Alloy actif), puis, 120 s plus tard, sur la même fenêtre : `{espace="rook-ceph"}` : **3 188** ; lignes de RGW portant `ecrivain` : **18** ; refus 403 : **14**, égaux aux comptes du pod. **Les refus de J6 et leur auteur sont consultables dans Grafana, sans rejouer J6** (Alloy relit les fichiers existants) |
| D6 | **Fausse** | **15 933 lignes perdues** (`ingester_error`), 26 364 envoyées depuis le redémarrage ; journal d'Alloy : 4 erreurs, motif « entry too far behind » (HTTP 400) : Loki refuse des lignes plus anciennes qu'une ligne déjà reçue dans le même flux, sans doute l'historique des fichiers tournés des pods du nœud. Les lignes de J6 ne sont pas touchées (comptes égaux au pod). **L'alerte `LignesPerdues` de la 19b a dû sonner** (non relue) |

**Écarts** :
- La ligne qui imprime l'empreinte de `pods.alloy` après la pose a tourné sans sudo (« Permission denied ») : empreinte relue ensuite par ssh et sudo, hors script, égale au dépôt.
- `ls /etc/alloy/config/` sans sudo (« Permission denied ») : la liste des fichiers d'Alloy avant la pose n'est pas relevée.
- Lecture du journal d'Alloy par ssh et sudo **hors script** (motifs seuls).

**Écart de configuration en service** : `pods.alloy` reste posé sur `sc-stockage`, contre la ligne 262 de `journalisation.sh` de la 19b. À retirer avec l'essai ou à garder : choix du propriétaire.
