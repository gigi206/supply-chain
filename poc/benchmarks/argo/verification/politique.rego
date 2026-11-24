# Vérification d'une provenance de l'attesteur, par cosign verify-attestation --policy (ni Conforma, ni Kyverno).
# Les attentes viennent du vérificateur, jamais de la provenance jugée (SLSA v1.2, « Forming expectations »).
# @CONSTRUCTEUR@, @TYPE@, @DEPOT@, @COMMIT@, @MODELE@ : remplacés par l'appelant.
package signature

import rego.v1

default allow := false

attendu := {
	"constructeur": "@CONSTRUCTEUR@",
	"type": "@TYPE@",
	"depot": "git+@DEPOT@",
	"commit": "@COMMIT@",
	"modele": "@MODELE@",
}

allow if {
	input.predicateType == "https://slsa.dev/provenance/v1"
	d := input.predicate.buildDefinition
	d.buildType == attendu.type
	input.predicate.runDetails.builder.id == attendu.constructeur
	d.internalParameters.modele.specSha256 == attendu.modele

	# La source jugée est l'unique dépendance git, et le commit soumis est le même.
	git := [x | some x in d.resolvedDependencies; startswith(x.uri, "git+")]
	count(git) == 1
	git[0].uri == attendu.depot
	git[0].digest.gitCommit == attendu.commit
	params := {p.name: p.value | some p in d.externalParameters.spec.arguments.parameters}
	params.commit == attendu.commit
	concat("", ["git+", params.depot]) == attendu.depot

	# Paramètres externes : rien d'autre que le modèle et ses paramètres.
	object.keys(d.externalParameters) == {"spec"}
	object.keys(d.externalParameters.spec) == {"arguments", "workflowTemplateRef"}
	count(input.subject) == 1
}
