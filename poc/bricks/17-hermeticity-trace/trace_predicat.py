#!/usr/bin/env python3
"""Brique 17, voie 1 : convertisseur des événements Tetragon (export JSON) en prédicat in-toto runtime-trace v0.2.

Champs écrits d'après la spec relevée par J8 (in-toto/attestation, commit 50bf0171, lignes 102 à 223) :
  monitor.type, monitor.configSource ; monitoredProcess.hostID, .type, .event ; monitorLog.process, monitorLog.network ;
  metadata.buildStartedOn, .buildFinishedOn ; plus une extension de filtre (comptes vus et gardés).
Sortie : le prédicat seul (cosign attest-blob --predicate construit l'énoncé et son sujet), JSON trié, déterministe.

Liste fermée de champs : rien d'autre que ce qui est écrit ici ne passe des événements au prédicat.
Périmètre : les seuls événements dont process.docker est le préfixe de l'identifiant du conteneur témoin.
Parent : gardé seulement si son exec_id est celui d'une exécution observée dans ce même conteneur ; sinon « non observé »
(J7 et J9 : le parent rapporté est faux quand il est né avant que l'agent soit prêt).

Usage : python3 -I trace_predicat.py <événements.jsonl> <pod.json> <conteneur> <nom-politique> <sha256-politique>
                                     <hostID> <type> > predicat.json
"""
import json
import sys

MONITEUR = "https://github.com/cilium/tetragon/v1.8.0"
FILTRE = "https://supply-chain.example/runtime-trace/filtre/v1"
PROTOCOLES = {"IPPROTO_TCP": "tcp", "IPPROTO_UDP": "udp"}


def main(argv):
    if len(argv) != 8:
        sys.exit(__doc__)
    evenements, pod_json, conteneur, nom_politique, sha_politique, host_id, type_processus = argv[1:]
    pod = json.load(open(pod_json, encoding="utf-8"))
    statut = [c for c in pod["status"]["containerStatuses"] if c["name"] == conteneur]
    if len(statut) != 1:
        sys.exit(f"conteneur {conteneur} : {len(statut)} statut(s)")
    ident = statut[0]["containerID"].split("://", 1)[1]
    fin = statut[0]["state"]["terminated"]

    vus, gardes, prefixes = 0, [], set()
    for ligne in open(evenements, encoding="utf-8"):
        if not ligne.startswith("{"):
            continue
        vus += 1
        e = json.loads(ligne)
        for genre in ("process_exec", "process_kprobe"):
            if genre in e:
                docker = e[genre].get("process", {}).get("docker", "")
                if docker and ident.startswith(docker):
                    gardes.append((e["time"], genre, e[genre]))
                    prefixes.add(docker)

    gardes.sort(key=lambda g: (g[0], g[2]["process"]["exec_id"]))
    observes = {c["process"]["exec_id"] for _, genre, c in gardes if genre == "process_exec"}

    def processus(p):
        return {"binary": p["binary"], "pid": p["pid"], "execId": p["exec_id"]}

    def parent(c):
        q = c.get("parent")
        if q and q.get("exec_id") in observes:
            return {"binary": q["binary"], "pid": q["pid"], "execId": q["exec_id"]}
        return {"statut": "non observé"}

    proc, reseau = [], []
    for t, genre, c in gardes:
        p = c["process"]
        if genre == "process_exec":
            proc.append({"eventType": "process_exec", "time": t, "processBinary": p["binary"],
                         "arguments": p.get("arguments", ""), "pid": p["pid"], "uid": p["uid"],
                         "execId": p["exec_id"], "parent": parent(c)})
        elif c.get("function_name") == "tcp_connect":
            s = [a["sock_arg"] for a in c.get("args", []) if "sock_arg" in a]
            if len(s) != 1:
                sys.exit(f"tcp_connect sans sock_arg unique : {p['exec_id']}")
            reseau.append({"ip": s[0]["daddr"], "port": s[0]["dport"],
                           "protocol": PROTOCOLES.get(s[0].get("protocol", ""), s[0].get("protocol", "").lower()),
                           "invokingProcess": dict(processus(p), parent=parent(c)), "time": t})

    predicat = {
        "monitor": {"type": MONITEUR, "configSource": {"name": nom_politique, "digest": {"sha256": sha_politique}}},
        "monitoredProcess": {"hostID": host_id, "type": type_processus, "event": "urn:uuid:" + pod["metadata"]["uid"]},
        "monitorLog": {"process": proc, "network": reseau},
        "metadata": {"buildStartedOn": fin["startedAt"], "buildFinishedOn": fin["finishedAt"],
                     FILTRE: {"conteneur": conteneur, "prefixesDocker": sorted(prefixes), "evenementsVus": vus,
                              "evenementsGardes": len(gardes)}},
    }
    json.dump(predicat, sys.stdout, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    sys.stdout.write("\n")


if __name__ == "__main__":
    main(sys.argv)
