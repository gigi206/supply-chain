# Oracle du contrôle 7 : les vraies règles de scan.rego (07a) sur les entrées du banc, toutes en un appel (input.cas).
# scan.rego lit digest et statements à la racine, l'heure du système et les seuils dans data : remplacés ici, rien d'autre.
package oracle

import rego.v1

import data.scan

_seuils := {"scan_age_max_jours": 7, "base_age_max_jours": 3, "vex_age_max_jours": 30, "vex_statuts_acceptes": ["not_affected"]}

_entree(c) := object.union(object.filter(c, ["statements"]), {"digest": c.appelant.digest})

verdicts[nom] := codes if {
	some nom, c in input.cas
	codes := {d.code |
		some d in scan.deny with input as _entree(c)
			with time.now_ns as time.parse_rfc3339_ns(c.horloge)
			with data.rule_data__configuration__ as _seuils
	}
}
