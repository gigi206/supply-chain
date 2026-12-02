#!/usr/bin/env bash
# Brique 14, suite de J1 : côté distribution de dnf-plugins-core, hors ligne, sur le modèle de m1b-dnf-conditions.sh de la 05.
# Le paquet lu est le python3-dnf-plugins-core de l'image de bootstrap de mock de la 05 (sha256 relevé dans
# poc/bricks/05-rpm-mock/builders/bootstrap-liste.txt), déjà présent dans le cache local ; rien n'est téléchargé.
# rpm est celui de la racine extraite par le troisième banc de M1b (05), lancé sans réseau (unshare -n), le paquet monté en
# lecture seule sur /mnt de cette racine (montage limité à l'espace de noms, aucun fichier de la racine modifié).
# Sortie : entrées du changelog des 12 derniers mois (date, version, première ligne ; adresses retirées), lignes citant RHEL-, CVE- ou fix.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/14-snapshots-distro/dnfpc-changelog.sh > poc/bricks/14-snapshots-distro/resultats/dnfpc-changelog.log 2>&1
set -euo pipefail
export LC_ALL=C
R=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine
D=$HOME/.cache/supply-chain-poc/05/m1b-boot-20261118T214226Z/outils/m/rpms
F=python3-dnf-plugins-core-4.3.0-24.el9_7.noarch.rpm
S=3da2880ea5da6191bebb5f5fcdb66a807b04a58237011046d91c84db456d58bf
here=$(cd "$(dirname "$0")" && pwd)
A=$(date -u -d '1 year ago' +%s)
echo "# dnfpc-changelog.sh, début $(date -u +%FT%TZ) ; entrées comptées depuis $(date -u -d "@$A" +%F)"
echo "sha256 attendu (bootstrap-liste.txt de la 05) : $(grep -c "$S" "$here/../05-rpm-mock/builders/bootstrap-liste.txt") ligne(s)"
echo "sha256 du fichier lu : $(sha256sum "$D/$F" | cut -d' ' -f1)"
[ "$(sha256sum "$D/$F" | cut -d' ' -f1)" = "$S" ] || { echo "KO   empreinte différente, arrêt"; exit 1; }
unshare --map-auto --map-root-user --mount -n sh -c "mount --bind -o ro '$D' '$R/mnt' && chroot '$R' /usr/bin/rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE} ; construit le %{BUILDTIME:date} ; %{VENDOR} ; %{PACKAGER}\n' /mnt/$F 2>&1 && chroot '$R' /usr/bin/rpm -qp --qf '[%{CHANGELOGTIME}@@T@@%{CHANGELOGNAME}@@T@@%{CHANGELOGTEXT}@@FIN@@]' /mnt/$F" \
  | python3 -I -c '
import datetime, re, sys
a = int(sys.argv[1])
t = sys.stdin.read()
tete, _, reste = t.partition("\n")
print("paquet : " + re.sub(r"<[^>]*>", "<adresse retirée>", tete))
e = [x.strip().split("@@T@@", 2) for x in reste.split("@@FIN@@") if x.strip()]
r = [x for x in e if int(x[0]) >= a]
print(f"changelog : {len(e)} entrées en tout ; {len(r)} depuis un an")
print("entrée la plus récente : " + (datetime.datetime.fromtimestamp(int(e[0][0]), datetime.timezone.utc).strftime("%Y-%m-%d") + " ; " + re.sub(r"<[^>]*>", "<adresse retirée>", e[0][1])[:90] if e else "aucune"))
for t, n, x in r:
    n = re.sub(r"<[^>]*>", "<adresse retirée>", n); x = re.sub(r"<[^>]*@[^>]*>", "<adresse retirée>", x)
    l = [y.strip() for y in x.splitlines() if y.strip()]
    print(f"  {datetime.datetime.fromtimestamp(int(t), datetime.timezone.utc):%Y-%m-%d} ; {n[:90]} ; {len(l)} ligne(s) ; première : {l[0][:140] if l else chr(45)}")
    k = [y for y in l if re.search(r"RHEL-|CVE-|[Ff]ix", y)]
    print(f"    lignes citant RHEL-, CVE- ou fix : {len(k)}" + "".join(f"\n      {y[:140]}" for y in k[:3]))
' "$A"
echo "# fin $(date -u +%FT%TZ)"
