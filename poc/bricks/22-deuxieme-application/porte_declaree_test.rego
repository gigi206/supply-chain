# Brique 22 : tests des règles porte.recette_declaree et « aucune fermeture » de porte.fermeture_plateforme, lancés par regles.sh avec
# porte_test.rego, dont ils reprennent les fabriques (_tr, _dep, _prov, _r). Hors de la ConfigMap porte.
package porte_test

import rego.v1

import data.porte

_commune := "sha256:2222222222222222222222222222222222222222222222222222222222222222"

_recette := "sha256:3333333333333333333333333333333333333333333333333333333333333333"

_image_de_build := "sha256:4444444444444444444444444444444444444444444444444444444444444444"

_ref_appli := sprintf("%s/builds/valkey@%s", [_reg, _autre])

_avec_params(tr, params) := object.union(tr, {"spec": {"params": [{"name": k, "value": v} | some k, v in params]}})

_prep(fermeture, resultats) := _avec_params(
	_tr("preparer-entrees", _preparer, array.concat([_r("CHAINS-GIT_URL", _git)], resultats)),
	{"fermeture": fermeture},
)

_ferm := {"name": "FERMETURE_ARTIFACT_INPUTS", "type": "object", "value": {"uri": _uri_plateforme, "digest": _f_plateforme}}

_prep_gomod := _prep(sprintf("%s@%s", [_depot_plateforme, _f_plateforme]), [_ferm])

_prep_aucune := _prep("aucune", [])

_cons(digest, params) := _avec_params(_constr("construire-image", digest, "kata"), params)

_bons := {"recette-sha256": _recette, "builder": _image_de_build, "version": "9.2.2"}

_cons_bonne := _cons(_commune, _bons)

_pub := _tr("publier-image", _publier_i, [_r("IMAGE_URL", "x"), _r("IMAGE_DIGEST", "y")])

_prov_appli(taches) := _prov(sprintf("%s/builds/valkey", [_reg]), _autre, [_dep(t) | some t in taches], "2026-12-31T10:00:00Z")

_attendu := {"attendu_tache": _commune, "attendu_recette": _recette, "attendu_builder": _image_de_build, "attendu_fermeture": "gomod"}

_sans := object.union(_attendu, {"attendu_fermeture": "aucune"})

# Codes de la porte pour une image, ses provenances et les valeurs de --extra-rule-data
_verdict(ref, provenances, valeurs) := {d |
	some d in porte.deny with input as {"image": {"ref": ref, "signatures": [{}]}, "attestations": provenances}
		with data.rule_data__configuration__ as object.union(_regles, valeurs)
		with data.config.default_sigstore_opts as _opts
		with ec.sigstore.verify_attestation as _verif_bonne
}

_codes_appli(taches, valeurs) := _codes(_verdict(_ref_appli, [_prov_appli(taches)], valeurs))

_recette_refusee(taches, valeurs) if _codes_appli(taches, valeurs) == {"porte.recette_declaree"}

_fermeture_refusee(taches, valeurs) if _codes_appli(taches, valeurs) == {"porte.fermeture_plateforme"}

_trois(c) := [_prep_gomod, c, _pub]

test_declaree_admise if count(_codes_appli(_trois(_cons_bonne), _attendu)) == 0

test_declaree_recette_dans_la_tache_admise if {
	v := {"attendu_tache": _construire, "attendu_fermeture": "gomod"}
	count(_codes_appli(_trois(_cons(_construire, {"version": "v2.11.9"})), v)) == 0
}

test_declaree_sans_valeur_refusee if _recette_refusee(_trois(_cons_bonne), {})

test_declaree_sans_tache_attendue_refusee if _recette_refusee(_trois(_cons_bonne), object.remove(_attendu, ["attendu_tache"]))

test_declaree_sans_recette_attendue_refusee if _recette_refusee(_trois(_cons_bonne), object.remove(_attendu, ["attendu_recette"]))

test_declaree_sans_builder_attendu_refusee if _recette_refusee(_trois(_cons_bonne), object.remove(_attendu, ["attendu_builder"]))

test_declaree_sans_fermeture_attendue_refusee if _recette_refusee(_trois(_cons_bonne), object.remove(_attendu, ["attendu_fermeture"]))

test_declaree_fermeture_attendue_inconnue_refusee if _recette_refusee(_trois(_cons_bonne), object.union(_attendu, {"attendu_fermeture": "cargo"}))

test_declaree_autre_tache_refusee if _recette_refusee(_trois(_cons(_construire, _bons)), _attendu)

test_declaree_autre_recette_refusee if _recette_refusee(_trois(_cons(_commune, object.union(_bons, {"recette-sha256": _autre}))), _attendu)

test_declaree_autre_builder_refuse if _recette_refusee(_trois(_cons(_commune, object.union(_bons, {"builder": _autre}))), _attendu)

test_declaree_recette_absente_refusee if _recette_refusee(_trois(_cons(_commune, {"version": "9.2.2"})), _attendu)

# Valeurs vides ou mal formées des deux côtés : égales entre elles, donc refusées par leur forme
test_declaree_valeurs_mal_formees_refusees if {
	every v in ["", "sha256:abc", "absente"] {
		_recette_refusee(_trois(_cons(_commune, object.union(_bons, {"recette-sha256": v}))), object.union(_attendu, {"attendu_recette": v}))
		_recette_refusee(_trois(_cons(_commune, object.union(_bons, {"builder": v}))), object.union(_attendu, {"attendu_builder": v}))
	}
}

# Recette dans la tâche (forme de la 21), mais une recette ou une image de build annoncée, ou reçue sans être annoncée
test_declaree_formes_melangees_refusees if {
	seule := {"attendu_tache": _commune, "attendu_fermeture": "gomod"}
	_recette_refusee(_trois(_cons(_commune, {"version": "x"})), object.union(seule, {"attendu_recette": _recette}))
	_recette_refusee(_trois(_cons(_commune, {"version": "x"})), object.union(seule, {"attendu_builder": _image_de_build}))
	_recette_refusee(_trois(_cons(_commune, {"recette-sha256": _recette})), seule)
	_recette_refusee(_trois(_cons(_commune, {"builder": _image_de_build})), seule)
}

test_declaree_deux_constructions_dont_une_mauvaise_refusee if {
	_recette_refusee([_prep_gomod, _cons_bonne, _cons(_commune, object.union(_bons, {"recette-sha256": _autre})), _pub], _attendu)
	_recette_refusee([_prep_gomod, _cons_bonne, _cons(_construire, _bons), _pub], _attendu)
}

test_declaree_sans_construction_refusee if _recette_refusee([_prep_gomod, _pub], _attendu)

test_sample_app_hors_declaration if {
	ref := sprintf("%s/builds/sample-app@%s", [_reg, _f_hote])
	not "porte.recette_declaree" in _codes(_verdict(ref, [_nouvelle], {}))
	"porte.recette_declaree" in _codes(_verdict(sprintf("%s/builds/sample-app-2@%s", [_reg, _f_hote]), [_nouvelle], {}))
	"porte.recette_declaree" in _codes(_verdict(ref, [_nouvelle], _attendu))
}

# R-11 : hors déclaration, mais construite par une tâche qui reçoit sa recette ; un seul des paramètres suffit, même vide
test_sample_app_recette_recue_refusee if {
	ref := sprintf("%s/builds/sample-app@%s", [_reg, _f_hote])
	every params in [_bons, {"recette": "FROM builder"}, {"recette-sha256": ""}, {"builder": _image_de_build}] {
		"porte.recette_declaree" in _codes(_verdict(ref, [_prov_appli(_trois(_cons(_commune, params)))], {}))
	}
	not "porte.recette_declaree" in _codes(_verdict(ref, [_prov_appli(_trois(_cons(_commune, {"version": "x"})))], {}))

	# la préparation de sample-app reçoit elle aussi une image de build : elle ne compte pas
	prep := _avec_params(_prep_gomod, {"builder": _image_de_build})
	not "porte.recette_declaree" in _codes(_verdict(ref, [_prov_appli([prep, _cons(_construire, {"version": "x"}), _pub])], {}))
}

# Référence d'image absente de l'entrée : jugée comme une image déclarée
test_reference_absente_refusee if {
	some d in porte.deny with input as {"attestations": [_nouvelle]}
		with data.rule_data__configuration__ as _regles
		with data.config.default_sigstore_opts as _opts
		with ec.sigstore.verify_attestation as _verif_bonne
	d.code == "porte.recette_declaree"
}

test_deb_hors_de_la_regle if {
	not "porte.recette_declaree" in _codes(_juge_deb([_deb_bon]))
}

test_aucune_fermeture_admise if count(_codes_appli([_prep_aucune, _cons_bonne, _pub], _sans)) == 0

test_aucune_fermeture_non_declaree_refusee if _fermeture_refusee([_prep_aucune, _cons_bonne, _pub], _attendu)

test_aucune_declaree_mais_fermeture_presente_refusee if {
	_fermeture_refusee(_trois(_cons_bonne), _sans)
	_fermeture_refusee([_prep("aucune", [_ferm]), _cons_bonne, _pub], _sans)
}

test_aucune_declaree_sans_parametre_refusee if {
	_fermeture_refusee([_prep(sprintf("%s@%s", [_depot_plateforme, _f_plateforme]), []), _cons_bonne, _pub], _sans)
}

test_aucune_declaree_sans_preparation_refusee if _fermeture_refusee([_cons_bonne, _pub], _sans)

test_aucune_declaree_deux_preparations_dont_une_mauvaise_refusee if {
	_fermeture_refusee([_prep_aucune, _prep_gomod, _cons_bonne, _pub], _sans)
}

test_aucune_pour_sample_app_refusee if {
	ref := sprintf("%s/builds/sample-app@%s", [_reg, _f_hote])
	"porte.fermeture_plateforme" in _codes(_verdict(ref, [_prov_appli([_prep_aucune, _cons_bonne, _pub])], _sans))
}

# Séparément : une construction de deb, puis une préparation de deb qui imiterait « aucune »
test_aucune_avec_une_construction_deb_refusee if {
	"porte.fermeture_plateforme" in _codes_appli([_prep_aucune, _cons_bonne, _constr("construire-deb", _construire_deb, "kata"), _pub], _sans)
}

test_aucune_avec_une_preparation_deb_refusee if {
	d := _avec_params(_tr("preparer-deb", _preparer_deb, [_r("CHAINS-GIT_URL", _git)]), {"fermeture": "aucune"})
	"porte.fermeture_plateforme" in _codes_appli([_prep_aucune, _cons_bonne, d, _pub], _sans)
}

# TaskRun lancés seuls : la bibliothèque écarte leurs provenances, aucune tâche n'est vue
test_taskruns_seuls_refuses if {
	p := json.patch(_prov_appli(_trois(_cons_bonne)), [{
		"op": "replace", "path": "/statement/predicate/buildDefinition/externalParameters/runSpec",
		"value": {"taskRef": {"resolver": "bundles"}},
	}])
	{"porte.taches_vues", "porte.recette_declaree"} == _codes(_verdict(_ref_appli, [p], _attendu))
}
