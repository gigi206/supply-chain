"""Mutations : chaque garde retirée une à une doit être vue, dans l'enveloppe (tests Go) et dans les règles (parité sur un échantillon).
Témoin d'abord : la copie non modifiée passe. Usage : unshare -rn /usr/bin/python3 -I mutations.py <cache> <go> [go|scan]"""
import os, pathlib, shutil, subprocess, sys

ICI, C, GO = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1]), sys.argv[2]
QUOI = sys.argv[3:] or ["go", "scan"]
M = C / "travail-mutations"
shutil.rmtree(M, ignore_errors=True)
(M / "x").mkdir(parents=True)
(M / "bricks").symlink_to(ICI.parents[1] / "bricks")
env = {**os.environ, "PATH": "/usr/bin:/bin"}

GO_MUT = {
    "juger.go": [
        ('if !ok || vus[x.Policy] {', 'if !ok {'), ('if !ok || vus[x.Policy] {', 'if (!ok && false) || vus[x.Policy] {'),
        ('if _, ex := x.Properties["exceptions"]; ex {', 'if _, ex := x.Properties["exceptions"]; ex && false {'),
        ('err != nil || len(l) == 0 {', 'err != nil {'), ('err != nil || len(l) == 0 {', '(err != nil && false) || len(l) == 0 {'),
        ('if len(vus) != len(codes) {', 'if false {'), ('if r.Summary[k] != n[k] {', 'if r.Summary[k] != n[k] && false {'), ('if (code == 0) != (n["fail"] == 0) {', 'if false {'),
        ('default:\n\t\t\treturn nil', 'case "zut":\n\t\t\treturn nil'), ('|| !i.Mode().IsRegular()', '|| i == nil'), ('if len(m) == 0 {', 'if false {'),
        ('x.Niveau != "refus" && x.Niveau != "avertissement" ||', ''), ('|| !strings.Contains(x.Code, ".")', ''), ('\td.DisallowUnknownFields()\n', ''),
    ],
    "reglages.go": [
        ('\td.DisallowUnknownFields() // une faute de frappe ne doit pas passer pour un réglage\n', ''), ('if d.More() {', 'if false {'),
        ('if strings.TrimSpace(motif) == "" {', 'if false {'), ('if touche && x.Intouchable {', 'if false {'), ('if n == 0 {', 'if false {'),
        ('if x.Intouchable && meilleur(r.Inclure, x, "") == 0 {', 'if false {'), ('if (e.Digest == "") == (e.Depot == "") {', 'if false {'),
        ('e.Digest != "" && !reDigest.MatchString(e.Digest) ||', ''), ('|| e.Depot != "" && !reDepot.MatchString(e.Depot)', ''),
        ('e.JusquA.IsZero() ||', ''), ('|| !e.APartirDe.IsZero() && !e.APartirDe.Before(e.JusquA)', ''), ('if strings.TrimSpace(e.Reference) == "" {', 'if false {'),
        ('if a.JusquA.IsZero() {', 'if false {'), ('"exclure", c.Valeur, c.Motif, true', '"exclure", c.Valeur, c.Motif, false'),
        ('"exception", e.Valeur, e.Motif, true', '"exception", e.Valeur, e.Motif, false'), ('"adoucir", a.Valeur, a.Motif, true', '"adoucir", a.Valeur, a.Motif, false'),
        ('if avecTerme && !large && t != terme {', 'if avecTerme && !large && t != terme && false {'), ('if avecTerme && !large && t != terme {', 'if avecTerme && (large || t != terme) {'),
        ('if vp != "*" && vp != paquet {', 'if vp != "*" && vp != paquet && false {'), ('return !avecRegle || vr == "*" || vr == regle', 'return !avecRegle || vr == "*" || vr == regle || true'),
        ('return i > meilleur(r.Exclure, x, terme)', 'return i >= meilleur(r.Exclure, x, terme)'), ('return i > meilleur(r.Exclure, x, terme)', 'return i > meilleur(r.Exclure, x, terme) || true'),
        ('(e.Digest != "" && e.Digest == digest || e.Depot != "" && e.Depot == depot) &&', ''), ('!heure.Before(e.APartirDe) && ', ''), (' && heure.Before(e.JusquA)\n', '\n'),
        ('heure.Before(a.JusquA)', 'true'), ('if !r.retenue(x, t) {', 'if false {'), ('if len(v.Violations) > 0 {', 'if false {'),
        ('if len(v.Succes)+len(v.Violations)+len(v.Avertissements) == 0 {', 'if false {'), ('x.Niveau == "avertissement" ||', ''),
        ('if !heure.Before(e.JusquA) {', 'if false {'), ('l = slices.Compact(l)', ''),
        ('`\\Asha256:[0-9a-f]{64}\\z`', '`sha256:[0-9a-f]+`'), ('`\\A[a-z0-9.-]+(:[0-9]+)?(/[a-z0-9]+([._-]+[a-z0-9]+)*)+\\z`', '`.`'), ('(/[a-z0-9]+([._-]+[a-z0-9]+)*)+', '(/[a-z0-9._-]+)+'),
        ('if t != "" {\n\t\ts += 100', 'if t != "" {\n\t\ts += 0'), ('if avecRegle && vr != "*" && vr != "" {', 'if avecRegle && vr != "*" && vr != "" && false {'),
    ],
    "main.go": [
        ('!reDepot.MatchString(depot) || ', 'depot == "zut" || '), ('|| !reDigest.MatchString(digest) ', ''), ('|| "sha256:"+e.Appelant.Digest != digest', ''),
        ('if heure != "" && e.Horloge != heure {', 'if false {'), ('if o.Entree+o.Scan+o.Image+o.Heure+o.URL+o.Revision != "" {', 'if false {'), ('o.Image, o.Heure = r.Appelant.Image, r.Horloge', 'o.Image = r.Appelant.Image'), ('o.Image, o.Heure = r.Appelant.Image, r.Horloge', 'o.Heure = r.Horloge'),
        ('o.Cosign == "" || ', ''), ('o.Cle == "" || ', ''), ('o.CA == "" || ', ''), (' || o.Entree+o.Brut+o.Scan+o.Heure != "" {', ' {'), ('o.Entree+o.Brut+o.Scan+o.Heure', 'o.Entree+o.Brut+o.Heure'), ('o.Entree+o.Scan+o.Image', 'o.Entree+o.Image'), ('if o.Entree+o.Heure+o.URL+o.Revision != "" {', 'if false {'), ('if o.Entree+o.Heure+o.URL+o.Revision != "" {', 'if o.Heure+o.URL+o.Revision != "" {'), ('if o.Entree+o.Heure+o.URL+o.Revision != "" {', 'if o.Entree+o.URL+o.Revision != "" {'), ('if o.Entree+o.Heure+o.URL+o.Revision != "" {', 'if o.Entree+o.Heure != "" {'), ('b, err := os.ReadFile(o.Scan)\n\t\tif err != nil {\n\t\t\treturn "", err\n\t\t}\n', 'b, _ := os.ReadFile(o.Scan)\n'), ('e, err := lireScan(b, o.Image, o.Heure)\n\t\tif err != nil {', 'e, err := lireScan(b, o.Image, o.Heure)\n\t\tif err != nil && false {'), ('if o.URL+o.Revision != "" {', 'if o.URL != "" {'), ('if o.URL+o.Revision != "" {', 'if o.Revision != "" {'),
        ('o.Heure = v.Heure.Format(time.RFC3339)', 'o.Heure = ""'), ('v.Attestations, v.Alertes = vues, append(v.Alertes, notes...)', 'v.Attestations = vues\n\t\t_ = notes'), ('v.Attestations, v.Alertes = vues, append(v.Alertes, notes...)', 'v.Alertes = append(v.Alertes, notes...)\n\t\t_ = vues'),
        ('if *x, err = empreinte(f); err != nil {', 'if *x, err = empreinte(f); err != nil && false {'), ('w.Juge, w.Attestations, w.Alertes = v.Juge, v.Attestations, append(v.Alertes, w.Alertes...)', 'w.Attestations, w.Alertes = v.Attestations, append(v.Alertes, w.Alertes...)'),
        ('w.Juge, w.Attestations, w.Alertes = v.Juge, v.Attestations, append(v.Alertes, w.Alertes...)', 'w.Juge, w.Attestations = v.Juge, v.Attestations'), ('sort.Strings(noms)\n\th := ', 'sort.Strings(noms[:0])\n\th := '), ('noms := []string{"codes.json"}', 'noms := []string{}'),
    ],
    "entree.go": [
        ('\td.UseNumber()\n', ''), ('if _, err := d.Token(); err != io.EOF {\n\t\treturn errors', 'if false {\n\t\treturn errors'), ('"sha256:"+x == digest {', '"sha256:"+x != "" {'), ('if !porteSujet(p.Enonce, digest) {', 'if false {'),
        (' || m["name"] != "pipelineTask" {', ' {'), ('!ok || !a || m', '!ok || (!a && false) || m'), ('DecodeString(t)\n\t\t\tif err != nil {', 'DecodeString(t)\n\t\t\tif err != nil && false {'),
        ('if err := lireUn(x, &v); err != nil {', 'if err := lireUn(x, &v); err != nil && false {'), ('if err := lireUn(b, &p.Enonce); err != nil {', 'if err := lireUn(b, &p.Enonce); err != nil && false {'), ('p.Taches = append(p.Taches, v)', 'p.Taches = append(p.Taches[:0], v)'),
        ('p := provenance{Taches: []any{}}', 'p := provenance{}'), ('\td.DisallowUnknownFields()\n', ''), ('if _, err := d.Token(); err != io.EOF {\n\t\treturn nil', 'if false {\n\t\treturn nil'),
        ('if !reDepot.MatchString(depot) || ', 'if '), (' || !reDigest.MatchString(digest) {', ' {'), ('if _, err := time.Parse(time.RFC3339, r.Horloge); err != nil {', 'if _, err := time.Parse(time.RFC3339, r.Horloge); err != nil && false {'),
        ('if k != "git" || ', 'if k == "zut" || '), ('len(v) != 2 || ', ''), ('v["url"] == "" || ', ''), (' || v["revision"] == "" {', ' {'), ('append([]string{}, r.Signatures...)', 'r.Signatures'), ('Provenances: []provenance{}, ', ''),
        ('if e.Appelant.Source == nil {', 'if false {'), ('if !reDigest.MatchString(g) {', 'if false {'), ('p, err := lireProvenance(b, digest)\n\t\tif err != nil {\n\t\t\treturn nil, err\n\t\t}\n\t\te.', 'p, err := lireProvenance(b, digest)\n\t\tif err != nil {\n\t\t\tcontinue\n\t\t}\n\t\te.'),
        ('p, err := lireProvenance(b, g)\n\t\t\tif err != nil {\n\t\t\t\treturn nil, fmt.Errorf("fermeture : %w", err)', 'p, err := lireProvenance(b, g)\n\t\t\tif err != nil {\n\t\t\t\tcontinue'), ('lireProvenance(b, g)', 'lireProvenance(b, digest)'), ('e.Fermetures[ref] = []provenance{}\n', ''),
        ('`\\Aoci://', '`oci://'), ('(?:/[a-z0-9]+(?:[._-]+[a-z0-9]+)*)+)\\z`', '(?:/[a-z0-9]+(?:[._-]+[a-z0-9]+)*)+)`'), ('(?:/[a-z0-9]+(?:[._-]+[a-z0-9]+)*)+', '(?:/[a-z0-9._-]+)+'), ('m != nil && reDigest.MatchString(g) {', 'm != nil {'), ('p, err := lireProvenance(b, digest)\n\t\tif err != nil {\n\t\t\treturn nil, err\n\t\t}\n\t\tfor', 'p, err := lireProvenance(b, digest)\n\t\tif err != nil {\n\t\t\tcontinue\n\t\t}\n\t\tfor'),
        ('strings.TrimPrefix(digest, "sha256:"), depot, r.Appelant.Source', 'strings.TrimPrefix(digest, "sha256:"), "", r.Appelant.Source'), ('depot, r.Appelant.Source\n', 'depot, nil\n'), ('Horloge: r.Horloge, ', ''),
    ],
}
GO_MUT["collecte.go"] = [
    ('if !p.AppendCertsFromPEM(b) {', 'p.AppendCertsFromPEM(b)\n\tif false {'), ('&tls.Config{RootCAs: p, ', '&tls.Config{InsecureSkipVerify: true, '), ('return errors.New("redirection refusée")', 'return nil'),
    ('"--insecure-ignore-tlog", "--registry-cacert", c.ca, ', '"--insecure-ignore-tlog", '), ('"HOME=" + c.maison}', '"HOME=" + c.maison, "X=1"}'), ('!sorti || ctx.Err() != nil {', '!sorti && false {'),
    ('!ok || !reDepot.MatchString(depot) || !reDigest', '!ok || !reDigest'), (' || !reDigest.MatchString(digest) {\n\t\treturn 0', ' || digest == "" {\n\t\treturn 0'), ('if code != http.StatusOK || fmt', 'if fmt'), (' || fmt.Sprintf("sha256:%x", sha256.Sum256(b)) != digest {', ' || fmt.Sprintf("sha256:%x", sha256.Sum256(b)) == "" {'),
    ('err != nil || code != http.StatusNotFound {', 'err != nil {'), ('default:\n\t\treturn fmt.Errorf("referrers : code', 'case 999:\n\t\treturn fmt.Errorf("referrers : code'), ('if err := json.Unmarshal(b, &i); err != nil {', 'if err := json.Unmarshal(b, &i); err != nil && false {'),
    ('if h.Get("Link") != "" {', 'if h.Get("Link") == "zut" {'), ('if strings.HasPrefix(m.ArtifactType, "application/vnd.dev.sigstore.bundle") {', 'if m.ArtifactType == "application/vnd.dev.sigstore.bundle.v0.3+json" {'), ('if strings.HasPrefix(m.ArtifactType, "application/vnd.dev.sigstore.bundle") {', 'if false {'),
    ('m != "" && len(bytes.TrimSpace(s)) == 0 {', 'm != "" {'), ('m := reRien.FindString(e); m != "" && len', 'm := reRien.FindString(e); len'), ('err := json.Unmarshal(s, &l); err != nil || len(l) == 0 {', 'err := json.Unmarshal(s, &l); err != nil {'), ('err := json.Unmarshal(s, &l); err != nil || len(l) == 0 {', 'err := json.Unmarshal(s, &l); (err != nil && false) || len(l) == 0 {'),
    ('x.Critical.Type != typeImage || ', ''), (' || x.Critical.Image.Digest != digest {', ' {'), ('if ok || len(bytes.TrimSpace(s)) != 0 || m == nil {', 'if len(bytes.TrimSpace(s)) != 0 || m == nil {'), ('if ok || len(bytes.TrimSpace(s)) != 0 || m == nil {', 'if ok || (len(bytes.TrimSpace(s)) != 0 && false) || m == nil {'),
    ('r != "" && !ok {', 'r != "" {'), ('if r := reRien.FindString(e); r != "" && !ok {', 'if r := reRien.FindString(e); !ok {'), ('if !ok {\n\t\t\treturn nil, "", fmt.Errorf("cosign verify-attestation, type', 'if !ok && false {\n\t\t\treturn nil, "", fmt.Errorf("cosign verify-attestation, type'),
    ('if vues != n[t] {', 'if vues < n[t] {'), ('if vues != n[t] {', 'if vues > n[t] {'), ('if err != nil || v.PayloadType != typeEnveloppe || len(v.Signatures) == 0 {', 'if v.PayloadType != typeEnveloppe || len(v.Signatures) == 0 {'),
    ('v.PayloadType != typeEnveloppe || ', ''), (' || len(v.Signatures) == 0 {', ' {'), ('err != nil || objet(x, "predicateType") != t {', 'err != nil {'), ('err != nil || objet(x, "predicateType") != t {', '(err != nil && false) || objet(x, "predicateType") != t {'), ('if t == typeV1 {', 'if false {'), ('if t == typeV1 {', 'if true {'), ('sansSujets, "--type", typeAucun', '"--type", typeAucun'), ('sansSujets, "--type", t)', '"--type", t)'), ('if t == "" {', 'if false {'), ('err := json.Unmarshal(b, new(provenanceV1)); err != nil {', 'err := json.Unmarshal(b, new(provenanceV1)); err != nil && false {'), ('Type          string `json:"_type"`', 'Type          any    `json:"_type"`'), ('\t\tName   string\n\t\tDigest map[string]string', '\t\tName   any\n\t\tDigest map[string]string'), ('\t\tName   string\n\t\tDigest map[string]string', '\t\tName   string\n\t\tDigest any'), ('BuildType            string', 'BuildType            any'), ('ResolvedDependencies []descripteur', 'ResolvedDependencies any'), ('ID                  string', 'ID                  any'), ('Version             map[string]string', 'Version             any'), ('BuilderDependencies []descripteur', 'BuilderDependencies any'), ('InvocationID          string', 'InvocationID          any'), ('StartedOn, FinishedOn *time.Time', 'StartedOn, FinishedOn any'), ('Byproducts []descripteur', 'Byproducts any'), ('URI, Name, DownloadLocation, MediaType string', 'URI, Name, DownloadLocation, MediaType any'), ('Digest                                 map[string]string', 'Digest                                 any'), ('Content                                []byte', 'Content                                string'), ('Annotations                            map[string]any', 'Annotations                            any'), ('if err := json.Unmarshal(ligne, &v); err != nil {', 'if err := json.Unmarshal(ligne, &v); err != nil && false {'),
    ('{c.accessible, c.sansBundle} {', '{c.sansBundle} {'), ('{c.accessible, c.sansBundle} {', '{c.accessible} {'), ('if len(refs) > maxReferences {', 'if false {'), ('if err := c.sansBundle(ctx, f); err != nil {', 'if err := c.sansBundle(ctx, f); err != nil && false {'),
    ('noter(f, n)\n', '_ = n\n'), ('noter("signatures de l\'image", n)\n', '_ = n\n'), ('noter("attestations de l\'image", n)\n', '_ = n\n'), ('r.Signatures = append(r.Signatures, s...)\n', '_ = s\n'), ('append(r.Enonces, a.enonce), append(vues, a.vue)', 'append(r.Enonces, a.enonce), vues'), ('`(?m)^Error: none', '`(?m)Error: none'), ('`(?m)^Error: no (', '`(?m)no ('),
    ('r.Appelant.Image, r.Appelant.Source = image, source', 'r.Appelant.Image = image'), ('"GET"', '"GET"'),
]
GO_MUT["collecte.go"].pop()
GO_MUT["reglages.go"] += [('if correspond(c.Valeur, x, terme, false) && score(c.Valeur) > s {', 'if score(c.Valeur) > s {'), ('m, s := "non incluse", 0', 'm, s := "", 0')]
GO_MUT["juger.go"] += [('if x.Prealable != "" && !intouchable(m, x.Prealable) {', 'if false {'), ('return x.Intouchable && x.Niveau == "refus" && x.Prealable == ""', 'return x.Niveau == "refus" && x.Prealable == ""'),
                       ('return x.Intouchable && x.Niveau == "refus" && x.Prealable == ""', 'return x.Intouchable && x.Prealable == ""'), ('return x.Intouchable && x.Niveau == "refus" && x.Prealable == ""', 'return x.Intouchable && x.Niveau == "refus"')]
GO_MUT["main.go"] += [('os.O_EXCL', '0'), ('d.DisallowUnknownFields()\n\tif err := d.Decode(&v)', 'if err := d.Decode(&v)'), ('if _, err := d.Token(); err != io.EOF {\n\t\treturn false', 'if false {\n\t\treturn false'), ('image == "" || v.Image', 'v.Image'),
                      (' || v.Image != image {', ' {'), ('len(v.Violations) > 0 || len(v.NonJugees) > 0 || v.Motif', 'len(v.NonJugees) > 0 || v.Motif'), ('len(v.NonJugees) > 0 || v.Motif', 'v.Motif'), (' || v.Motif != "" || len(v.Succes) == 0', ' || len(v.Succes) == 0'),
                      (' || len(v.Succes) == 0) {', ') {'), ('return v.Verdict == "admis", nil', 'return v.Verdict != "refus", nil')]
GO_MUT["main.go"].append(('o.Cosign: &v.Juge.Cosign, ', ''))
GO_MUT["main.go"].append(('o.Heure = v.Heure.Format(time.RFC3339)\n\t\te, err := lireScan', 'o.Heure = ""\n\t\te, err := lireScan'))
GO_MUT["entree.go"] += [('if err := lireUn(b, &x); err != nil {\n\t\treturn nil, fmt.Errorf("scan', 'if err := lireUn(b, &x); err != nil && false {\n\t\treturn nil, fmt.Errorf("scan'), ('if err := sansDoublon(d); err != nil {\n\t\treturn nil', 'if err := sansDoublon(d); err != nil && false {\n\t\treturn nil'),
                       ('!ok || len(m) != 2 ||', '(!ok && false) || len(m) != 2 ||'), ('!ok || len(m) != 2 ||', '!ok ||'), (' || "sha256:"+digest != g {', ' || digest+g == "zut" {'), ('if vues[k] {', 'if false {'), ('vues[k] = true', 'vues[k] = false'),
                       ('if err := sansDoublon(d); err != nil {\n\t\t\treturn err', 'if err := sansDoublon(d); err != nil && false {\n\t\t\treturn err'), ("if g == '{' {", "if g == '[' {"), ('"horloge": horloge, "statements": enonces}', '"horloge": "2026-11-24T12:00:00Z", "statements": enonces}'),
                       ('"statements": enonces}', '"statements": enonces[:0]}'), ('vues := map[any]bool{}\n\tfor d.More() {', 'for d.More() {\n\t\tvues := map[any]bool{}')]
GO_MUT["reglages.go"] += [('if len(termes[x.Prealable]) > 0 {', 'if false {'), ('if len(v.NonJugees) > 0 && len(v.Violations) == 0 {', 'if false {')]
SCAN_MUT = [
    ('(19|20|21)[0-9]{2}-', '[0-9]{4}-'), (' && !format.datetime().validate({x}).hasValue()', ''), ('([01][0-9]|2[0-3]):[0-5][0-9])$', '[0-9]{2}:[0-9]{2})$'),
    ("&& object.appelant.digest.matches('^[0-9a-f]{64}$') ?", '?'), (".filter(e, variables.sha != 'absent'\"", '.filter(e, true"'),
    ("has(e.predicateType) && e.predicateType == '\" + TYPE + \"'\"", 'has(e.predicateType)"'), (" && s.digest.sha256 == variables.sha)\"", ')"'),
    ('timestamp(x.predicate.scannedAt) <= timestamp(e.predicate.scannedAt)', 'true'), ('timestamp(x.predicate.scannedAt) <= timestamp(e.predicate.scannedAt)', 'timestamp(x.predicate.scannedAt) < timestamp(e.predicate.scannedAt) || x == e'),
    ('"size(variables.recevables) > 0 && size', '"size'), (' && size(variables.recevables) == size(variables.candidats)', ''),
    ("{genre('p', 'vulnerabilities', 'list')} && {genre('p', 'malicious', 'list')} && {BASE}", "{genre('p', 'malicious', 'list')} && {BASE}"),
    ("{genre('p', 'vulnerabilities', 'list')} && {genre('p', 'malicious', 'list')} && {BASE}", "{genre('p', 'vulnerabilities', 'list')} && {BASE}"),
    ("&& {genre('p', 'malicious', 'list')} && {BASE}", "&& {genre('p', 'malicious', 'list')}"),
    (".all(v, {KEV_LISIBLE}) && {vulns('p')}", ""), (" && {vulns('p')}.all(v, {vex_lisible('v')})", ""), (" && type({v}.vex.status) == string", ""),
    ("variables.horloge - timestamp(p.scannedAt) >= duration('-5m')", "true"), ("duration('-5m')", "duration('-5h')"), ("{jours(SEUILS['scan_age_max_jours'])}", "duration('999999h')"),
    ("{jours(SEUILS['base_age_max_jours'])}", "duration('999999h')"), ("{jours(SEUILS['vex_age_max_jours'])}", "duration('999999h')"), ('"scan_age_max_jours": 7', '"scan_age_max_jours": 8'),
    ('"base_age_max_jours": 3', '"base_age_max_jours": 4'), ('"vex_age_max_jours": 30', '"vex_age_max_jours": 31'), ("DERIVE = \"duration('5m')\"", "DERIVE = \"duration('6m')\""),
    ("has(v.vex.status) && v.vex.status in {STATUTS} && ", ""), ("\"vex_statuts_acceptes\": [\"not_affected\"]", "\"vex_statuts_acceptes\": [\"not_affected\", \"fixed\"]"),
    (" && timestamp(v.vex.timestamp) <= timestamp(p.scannedAt) + {DERIVE}", ""), (" && v.kev && !{VEX_VALIDE}", " && !{VEX_VALIDE}"), (" && v.kev && !{VEX_VALIDE}", " && v.kev"),
    ("{KEV_LISIBLE} && v.kev && !{VEX_VALIDE}", "false"), ("p.malicious.map(m, type(m) == string ? m : '-')", "[]"), ("p.malicious.map(c, type(p.malicious[c]) == string ? p.malicious[c] : '-')", "[]"),
    (" : {genre(p, 'vulnerabilities', 'map')} ? {p}.vulnerabilities.map(c, {p}.vulnerabilities[c]) : [])", " : [])"),
]


def copie():
    d = M / "x/porte-kyverno"
    shutil.rmtree(d, ignore_errors=True)
    shutil.copytree(ICI, d, ignore=shutil.ignore_patterns("resultats"))
    return d


def tests_go(d):
    p = subprocess.run([GO, "test", "-count=1", "./..."], cwd=d / "porte", capture_output=True, text=True, env=env)
    return p.returncode == 0, "compilation" if "build failed" in p.stdout + p.stderr else ""


def parite(d):
    p = subprocess.run(["/usr/bin/python3", "-I", str(d / "parite.py"), "scan", str(C), "1.20.0", "echantillon"], capture_output=True, text=True, env=env)
    return p.returncode == 0, (p.stdout + p.stderr).strip().splitlines()[-1][:150]


def serie(nom, essai, mutations):
    bon, m = essai(copie())
    print(f"témoin {nom}, copie non modifiée : {'passe' if bon else 'ECHOUE'} {m}", flush=True)
    if not bon:
        sys.exit(1)
    vues = nulles = 0
    for f, a, b in mutations:
        d = copie()
        t = (d / f).read_text()
        if a not in t:
            print(f"NULLE {f} : motif absent : {a[:90]!r}", flush=True)
            nulles += 1
            continue
        (d / f).write_text(t.replace(a, b, 1))
        bon, m = essai(d)
        if bon:
            print(f"SURVIT {f} : {a[:100]!r} -> {b[:60]!r}", flush=True)
        elif m == "compilation":
            print(f"NULLE {f} : ne compile pas : {a[:90]!r}", flush=True)
            nulles += 1
        else:
            vues += 1
    print(f"BILAN {nom} : {vues} vues sur {len(mutations)}, {nulles} nulles", flush=True)


print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
if "go" in QUOI:
    serie("enveloppe", tests_go, [(f"porte/{f}", a, b) for f, l in GO_MUT.items() for a, b in l])
if "scan" in QUOI:
    serie("règles du scan", parite, [("regles_scan.py", a, b) for a, b in SCAN_MUT])
