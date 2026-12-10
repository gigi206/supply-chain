E="transporter verifier repetition vsa_essai rebuild vsa pousser_vsa lire_vsa"
[ $# = 1 ] && [[ " $E " == *" $1 "* ]] || { echo "usage : $0 ${E// /|}" >&2; exit 2; }
J=$R/d12-rv-$1.log
[ ! -e "$J" ] || { echo "existe déjà : $J (renommer un passage raté en -passageN)" >&2; exit 1; }
mkdir -p "$T"
# lectures anonymes garanties, comme anon() de d12-d2.sh : configuration de registre vide (pousser_vsa passe la sienne par
# --registry-config, explicite)
mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
export DOCKER_CONFIG=$T/anonyme
IP_ZOT=$(sed 's/\./\\./g' <<< "${ZOT%:*}") IP_VM=$(sed 's/\./\\./g' <<< "$VM_IP")
{
  echo "# ${0##*/} $1, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  # pas de « || » autour du sous-shell : set -e y resterait sans effet
  set +e
  ( set -e; "etape_$1" ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ), code $rc"
  exit $rc
} | sed -u -e "s#$IP_ZOT#[adresse du registre]#g" -e "s#$IP_VM#[IP de sc-replay]#g" -e "s#$HOME#~#g" \
    -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g' | tee "$J"
exit "${PIPESTATUS[0]}"
