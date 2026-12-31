# Brique 22 : copie de 21-applications/caddy-porte.rego, avec les valeurs de --extra-rule-data et une fermeture par référence (regles.sh).
# Mêmes règles que policy.yaml (collection slsa3, trusted_task, porte), sans ec validate image : la signature de l'image et celle
# des attestations ne sont pas vérifiées ici. Deux fonctions de ec sont simulées, parce que l'hôte ne joint pas Zot : la lecture
# des manifestes (aucun) et la vérification de la provenance de la fermeture (énoncés réels, donnés par l'entrée).
package banc22

import rego.v1

_opts := {"public_key": "clé simulée", "ignore_rekor": true}

_regles := object.union({"allowed_builder_ids": ["https://supply-chain.example/builders/tekton-chains@v1"]}, input.banc_attendus)

_manifestes(_) := {}

_verifier(ref, opts) := {"success": true, "errors": [], "attestations": [{"statement": e} | some e in input.banc_fermetures[ref]]} if {
	opts.public_key != ""
	input.banc_fermetures[ref]
} else := {"success": false, "errors": ["no matching attestations"], "attestations": []}

_paquets := {
	"attestation_type", "slsa_build_build_service", "slsa_build_scripted_build", "slsa_provenance_available",
	"slsa_source_correlated", "slsa_source_version_controlled", "tasks", "trusted_task", "porte",
}

_bruts contains [p, r] if {
	some p in _paquets
	some r in data[p].deny with data.rule_data__configuration__ as _regles
		with data.config.default_sigstore_opts as _opts
		with ec.oci.image_manifests as _manifestes
		with ec.sigstore.verify_attestation as _verifier
}

# include de policy.yaml : tout trusted_task et porte, le reste par la collection slsa3
_retenu(p, _) if p in {"trusted_task", "porte"}

_retenu(_, r) if "slsa3" in object.get(r, "collections", [])

refus contains {"code": r.code, "msg": r.msg} if {
	some [p, r] in _bruts
	_retenu(p, r)
}

ecartes contains r.code if {
	some [p, r] in _bruts
	not _retenu(p, r)
}

# Témoin : un paquet absent ne refuserait rien, en silence
presents contains p if {
	some p in _paquets
	is_set(data[p].deny) with data.rule_data__configuration__ as _regles
		with data.config.default_sigstore_opts as _opts
		with ec.oci.image_manifests as _manifestes
		with ec.sigstore.verify_attestation as _verifier
}
