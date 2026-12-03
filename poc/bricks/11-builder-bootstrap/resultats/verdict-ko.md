# Verdict proposé au doc 04 pour ko, après le relevé J1

**Statut** : verdict proposé le 03/12/2026, puis **inscrit au doc 04** sur décision du propriétaire : « À surveiller », verbatim, réponse reçue à 2026-12-03T13:33:50Z à la question « Quel verdict pour ko au doc 04 ? » (inscription à 2026-12-03T13:34:18Z ; ko ajouté à `tools/health/projects.tsv`). Le chemin critique n'est pas tranché.

- **Accord** : « Lance J1 », réponse du propriétaire à 2026-12-03T13:23:34Z.
- **Mesure** : [`j1-ko.log`](j1-ko.log), relevé lancé à 2026-12-03T13:24:44Z.
- **Fenêtres** : commits depuis le 04/09/2026 (90 jours) ; releases et avis depuis le 03/12/2025 (un an).
- **Script** : [`j1-releve.sh`](../j1-releve.sh), étape `ko`.

## Limites de la mesure

- **Scorecard** : « n/d », absence d'analyse par l'API publique. Le CLI demanderait une installation et un jeton : il n'est pas lancé.
- **Colonnes « construction » et « non » du tableau Scorecard** : elles sont posées par le script, sur un fichier d'une ligne. Ce ne sont ni une mesure ni un classement au chemin critique.
- **SECURITY.md** : seul le chemin à la racine du dépôt est lu. `.github/SECURITY.md`, `docs/SECURITY.md` et le dépôt `.github` de l'organisation ne sont pas lus (la 14 les avait lus pour ses dépôts).
- **Avis de sécurité** : seuls les avis GitHub du dépôt sont comptés.
- **Employeurs** : non relevés. Le script ne lit ni adresses ni domaines.
- **Fusions** : 2 comptes pour les 100 dernières PR fusionnées (76 et 24). Les deux ne sont pas des robots d'après leur nom, contrôle local fait dans le cache le 03/12. Ils ne sont pas nommés ici.
- **Provenance** : `multiple.intoto.jsonl` est attaché à la v0.19.1. Ni son contenu, ni sa signature, ni son signataire ne sont vérifiés. Aucune `.sig`, `.pem` ou bundle n'est attaché.
- **Non mesurés** : le délai de correction des CVE, le CLA, et les images OCI de ko.

## Grille du doc 04 (§1), à la lettre

| Critère | Mesure | Lecture |
|---|---|---|
| Release ≤ 6 mois | v0.19.1 du 29/06/2026, soit 5 mois et 4 jours au 03/12/2026 ; 3 releases en un an | tenu, de peu |
| Commits sur 90 jours | 34 | tenu |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | 10 comptes humains en 90 jours, le plus actif à 48 % ; employeurs non relevés | contributeurs tenus ; employeurs non mesurés |
| Processus de sécurité | SECURITY.md absent à la racine ; 0 avis publié | **manque** |
| Releases signées avec provenance | provenance in-toto attachée, non vérifiée ; aucune signature attachée | **non établi** |
| Délai de correction des CVE | non mesuré | — |
| CLA et éditeur unique | non relevé | — |
| Scorecard ≥ 6 | n/d | **non établi** |
| Maturité | 0.x (v0.19.1) | notée à part : À surveiller |
| Bus factor (fusions) | 2 comptes, dont un pour 76 % | « bus factor de 1 ou 2 » : **À surveiller** |

**Règle « Risqué »** (doc 04, §1) : aucune release depuis plus de 12 mois, projet archivé, mainteneur unique sans soutien, ou compromission non résolue.

- Les trois premiers cas ne sont pas réalisés : release de juin 2026, dépôt non archivé, deux comptes de fusion.
- La compromission n'est pas recherchée par ce relevé.

**Lecture à la lettre : « À surveiller ».** Un critère au moins manque (processus de sécurité), le bus factor est de 2 et la maturité est 0.x. Aucun cas de « Risqué » n'est réalisé parmi ceux que le relevé mesure.

**Précédent** : pulp_rpm a été inscrit « À surveiller » le 02/12/2026 avec SECURITY.md absent, Scorecard n/d et 74 fusions sur 100 par un même compte ([doc 04](../../../../docs/04-sante-projets.md), ligne 150, depuis l'inscription de ko). Le cas de ko est de même forme.

**Chemin critique** : ko ne servirait que si la reconstruction de Tekton passe par lui (point 2 du cadrage). Ce classement n'est pas tranché.
