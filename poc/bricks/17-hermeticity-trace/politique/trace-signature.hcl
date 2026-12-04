# Brique 17, J10 (additif à l'ADR 0003 accepté le 04/12/2026) : politique du seul secret trace-signature, détenu par l'hôte
# d'administration. Calque de lien-signature (09) : les appels du client hashivault de cosign (lecture de la clé publique,
# signature), plus la révocation de son propre secret. Ni les autres clés, ni export, ni sauvegarde, ni configuration de la
# clé, ni renouvellement, ni secrets kv.
path "transit/keys/trace" {
  capabilities = ["read"]
}
path "transit/sign/trace" {
  capabilities = ["update"]
}
path "transit/sign/trace/*" {
  capabilities = ["update"]
}
path "auth/token/revoke-self" {
  capabilities = ["update"]
}
