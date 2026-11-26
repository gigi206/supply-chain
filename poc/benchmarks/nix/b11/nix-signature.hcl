# Banc B11 (26/11/2026) : politique du seul signataire du cache Nix (calque de vex-signature de la 07b).
# Lecture de la clé publique et signature par la clé cache du moteur dédié nix-transit/, plus la révocation de son propre jeton.
# Ni les autres clés (nix-transit/ ou transit/), ni export, ni sauvegarde, ni configuration, ni rotation, ni jeton fils.
path "nix-transit/keys/cache" {
  capabilities = ["read"]
}
path "nix-transit/sign/cache" {
  capabilities = ["update"]
}
path "auth/token/revoke-self" {
  capabilities = ["update"]
}
