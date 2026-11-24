# Oracle du jugement des images : les vraies règles (bibliothèque conforma/policy ebd3fbd2, porte.rego, taches.yml) sur les entrées
# du banc, toutes en un appel (input.cas). Simulés, rien d'autre : ec.oci.image_manifests (format trusted_task_rules seulement,
# absent du service) et ec.sigstore.verify_attestation (rend les énoncés que le cas donne pour la référence, sinon un échec).
# Les contrôles intégrés à ec (signatures, schéma) sont hors de l'oracle.
package oracle

import rego.v1

# Sélection de politique/porte/policy.yaml : @slsa3, trusted_task, porte (opa eval n'applique aucun include).
_retenu(_, d) if "slsa3" in object.get(d, "collections", [])

_retenu(p, _) if p in {"trusted_task", "porte"}

_manifestes(_) := {}

_verification(ref, opts) := {"success": true, "errors": [], "attestations": a} if {
	opts.public_key != ""
	opts.ignore_rekor == true
	a := [{"statement": s} | some s in input.fermetures[ref]]
	count(a) > 0
} else := {"success": false, "errors": ["no matching attestations"], "attestations": []}

_regles := {"allowed_builder_ids": ["https://supply-chain.example/builders/tekton-chains@v1"]}

_opts := {"public_key": "-----BEGIN PUBLIC KEY-----\n(clé de Chains)\n-----END PUBLIC KEY-----\n", "ignore_rekor": true}

_deny(p) := s if {
	p == "attestation_type"
	s := data.attestation_type.deny
} else := s if {
	p == "slsa_build_build_service"
	s := data.slsa_build_build_service.deny
} else := s if {
	p == "slsa_build_scripted_build"
	s := data.slsa_build_scripted_build.deny
} else := s if {
	p == "slsa_provenance_available"
	s := data.slsa_provenance_available.deny
} else := s if {
	p == "slsa_source_correlated"
	s := data.slsa_source_correlated.deny
} else := s if {
	p == "slsa_source_version_controlled"
	s := data.slsa_source_version_controlled.deny
} else := s if {
	p == "tasks"
	s := data.tasks.deny
} else := s if {
	p == "trusted_task"
	s := data.trusted_task.deny
} else := s if {
	p == "porte"
	s := data.porte.deny
}

_warn(p) := s if {
	p == "tasks"
	s := data.tasks.warn
} else := s if {
	p == "trusted_task"
	s := data.trusted_task.warn
}

_paquets := {
	"attestation_type", "slsa_build_build_service", "slsa_build_scripted_build", "slsa_provenance_available",
	"slsa_source_correlated", "slsa_source_version_controlled", "tasks", "trusted_task", "porte",
}

# Contrôles intégrés à ec : au moins un énoncé vérifié (sinon ec s'arrête là), et le schéma JSON embarqué (pkg/schema, v0.10.42)
_integres(c) := {["builtin.attestation.signature_check", ""]} if {
	count(c.attestations) == 0
} else := {["builtin.attestation.syntax_check", ""] |
	some att in c.attestations
	schema := data.schemas[att.statement.predicateType]
	json.match_schema(att.statement, schema)[0] == false
}

# nom du cas -> {"refus": {[code, terme]}, "avertis": {[code, terme]}}
verdicts[nom] := {"refus": r | _integres(c), "avertis": w} if {
	some nom, c in input.cas
	r := {[d.code, object.get(d, "term", "")] |
		some p in _paquets
		some d in _deny(p) with input as c
			with ec.oci.image_manifests as _manifestes
			with ec.sigstore.verify_attestation as _verification
			with data.rule_data__configuration__ as _regles
			with data.config.default_sigstore_opts as _opts
		_retenu(p, d)
	}
	w := {[d.code, object.get(d, "term", "")] |
		some p in _paquets
		some d in _warn(p) with input as c
			with ec.oci.image_manifests as _manifestes
			with ec.sigstore.verify_attestation as _verification
			with data.rule_data__configuration__ as _regles
			with data.config.default_sigstore_opts as _opts
		_retenu(p, d)
	}
}
