"""Relevé public (API GitHub, lecture seule) : release, commits humains depuis le 26/08/2026 et domaines d'adresse, avis 2026."""
import collections, json, subprocess, datetime

DEPOTS = ["conforma/cli", "conforma/policy", "hermetoproject/hermeto", "open-policy-agent/opa", "open-policy-agent/conftest",
          "sigstore/cosign", "kyverno/kyverno", "carabiner-dev/ampel", "sigstore/policy-controller", "in-toto/witness",
          "anchore/syft", "CycloneDX/cyclonedx-gomod", "gomods/athens", "verdaccio/verdaccio", "Azure/dalec", "moby/buildkit",
          "oracle/macaron", "notaryproject/ratify", "slsa-framework/slsa-verifier"]


def gh(chemin):
    p = subprocess.run(["gh", "api", chemin], capture_output=True, text=True)
    if p.returncode:
        return None
    return json.loads(p.stdout)


print("#", datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "commits depuis 2026-08-26, au plus 300 par dépôt")
for d in DEPOTS:
    r = gh(f"repos/{d}")
    if r is None:
        print(f"{d}|ILLISIBLE")
        continue
    n, dom, auteurs = 0, collections.Counter(), collections.Counter()
    for page in (1, 2, 3):
        l = gh(f"repos/{d}/commits?since=2026-08-26T00:00:00Z&per_page=100&page={page}") or []
        for c in l:
            a = c["commit"]["author"]
            log = (c.get("author") or {}).get("login", "")
            if (c.get("author") or {}).get("type") == "Bot" or log.endswith("[bot]") or "bot" in a["name"].lower().split("-") or "[bot]" in a["name"]:
                continue
            n += 1
            dom[a["email"].lower().rsplit("@", 1)[-1]] += 1
            auteurs[log or a["name"]] += 1
        if len(l) < 100:
            break
    rel = gh(f"repos/{d}/releases/latest") or {}
    av = gh(f"repos/{d}/security-advisories?per_page=100") or []
    av26 = collections.Counter(x["severity"] for x in av if (x.get("published_at") or "") >= "2026")
    rh = sum(v for k, v in dom.items() if k == "redhat.com" or k.endswith(".redhat.com"))
    print(f"{d}|{(r.get('license') or {}).get('spdx_id')}|archive={r['archived']}|release {rel.get('tag_name')} {str(rel.get('published_at'))[:10]}|"
          f"redhat {rh}/{n}|domaines {dom.most_common(4)}|auteurs {len(auteurs)}, premier {auteurs.most_common(1)[0][1] if auteurs else 0}|avis 2026 {dict(av26)}")
