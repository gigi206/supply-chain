# Brique 21, étape D : relevé dans sc-replay, compte replay, SANS sudo, lecture seule. Lu par bash -s depuis caddy-rv-domaine.sh releve.
# Argument : place libre exigée, en Mo.
set -uo pipefail
export LC_ALL=C
BESOIN=$1
ko=0
ok() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; ko=1; fi; }
echo "## système"
echo "$(hostname) ; $(uname -r) ; $(nproc) vCPU ; $(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo) Mi ; $(id -un) ; $(date -u +%FT%TZ)"
echo "## place"
df -BM / /var/lib /tmp | awk '{print "  " $1, $2, $4, $6}'
l=$(df -BM --output=avail / | tail -1 | tr -dc 0-9)
[ "$l" -ge "$BESOIN" ] && echo "place libre : $l Mo ($BESOIN exigés) : suffisante" || echo "place libre : $l Mo ($BESOIN exigés) : INSUFFISANTE avant nettoyage"
echo "## restes des rejeux précédents (Mo, ce que replay peut lire)"
for d in /home/replay/* /var/tmp/*; do [ -d "$d" ] && printf '  %s %s\n' "$(du -sm "$d" 2> /dev/null | cut -f1)" "$d"; done
echo "## chemins de caddy"
for d in /home/replay/caddyrv /var/lib/caddyrv-buildkit; do ok "$d" "$([ -e "$d" ] && echo présent || echo absent)" absent; done
echo "## outils du domaine"
ok "Go" "$(/usr/local/go/bin/go version 2>&1)" "go version go1.26.11 linux/amd64"
ok "BuildKit" "$(buildkitd --version 2>&1 | awk '{print $3}')" v0.25.2
ok "busybox" "$([ -x /bin/busybox ] && echo présent || echo absent)" présent
echo "     relevé, sans attendu : $(dpkg-query -W -f='${Package} ${Version}' busybox-static 2>&1)"
for o in buildctl runc oras cosign git openssl unshare runuser chroot; do ok "$o" "$(PATH=$PATH:/usr/sbin:/sbin command -v "$o" > /dev/null && echo présent || echo absent)" présent; done
ok "unshare -rn" "$(unshare -rn true 2>&1 && echo admis)" admis
echo "## clé du domaine (présence seulement, jamais lue)"
for f in cosign.key cosign.pub mot-de-passe; do ok "$f" "$(test -s "/home/replay/vsa/$f" && echo présent || echo absent)" présent; done
[ $ko = 0 ] && echo "bilan : tout OK (hors place)" || { echo "bilan : au moins un KO"; exit 1; }
