# Jalon B16 (27/11/2026) : politique du seul signataire des provenances du cache Nix (calque de nix-signature, B11).
# Lecture de la clé publique et signature par la clé attestation du moteur nix-transit/, plus la révocation de son propre jeton.
# Ni la clé cache (narinfo), ni les autres clés, ni export, ni sauvegarde, ni configuration, ni rotation, ni jeton fils.
path "nix-transit/keys/attestation" {
  capabilities = ["read"]
}
path "nix-transit/sign/attestation" {
  capabilities = ["update"]
}
path "auth/token/revoke-self" {
  capabilities = ["update"]
}
