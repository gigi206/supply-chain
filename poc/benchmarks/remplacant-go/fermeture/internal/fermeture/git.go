package fermeture

import (
	"bytes"
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"fermeture/internal/commun"
	"fermeture/internal/depotgit"
	"fermeture/internal/empreinte"
	"fermeture/internal/valeur"
)

// Dépendances git : git sert, sans configuration du poste, sans crochet, sans sous-module, en https, à un commit
// entier ; chaque objet atteint est relu et son nom recalculé. Port de la partie git de fermer.py.

var (
	reSSH       = regexp.MustCompile(`^ssh://git@|^git@([^:]+):`)
	reNonNom    = regexp.MustCompile(`[^A-Za-z0-9._\-]`)
	reTransport = regexp.MustCompile(`(?i)could not resolve host|failed to connect|connection (?:reset|refused|timed out)|timed out|early eof|rpc failed|` +
		`unexpected disconnect|remote end hung up|gnutls|ssl|tls|transfer closed|recv failure|empty reply|http/2 stream|returned error: (?:5\d\d|429)`)
)

// GitParDefaut : /usr/bin/git, ou FERMETURE_GIT (chemin absolu) ; jamais une recherche dans le PATH.
func GitParDefaut() string {
	if g := os.Getenv("FERMETURE_GIT"); g != "" {
		return g
	}
	if g := os.Getenv("FERMER_GIT"); g != "" {
		return g
	}
	return "/usr/bin/git"
}

// HTTPSDe suit https_de : formes ssh vers https.
func HTTPSDe(depot string) string {
	return reSSH.ReplaceAllStringFunc(depot, func(m string) string {
		s := reSSH.FindStringSubmatch(m)
		if s[1] != "" {
			return "https://" + s[1] + "/"
		}
		return "https://"
	})
}

func (f *Fermeture) git(e commun.Entree) (commun.Entree, error) {
	if e.Depot == nil {
		return commun.Entree{}, commun.Refuser("dépendance git sans adresse")
	}
	depot := HTTPSDe(*e.Depot)
	if err := f.Net.Controler(depot); err != nil {
		return commun.Entree{}, err
	}
	archive := e.Type == "composer"
	cle := depot + "\x00" + commun.Val(e.Commit) + "\x00" + map[bool]string{true: "True", false: "False"}[archive]
	f.mu.Lock()
	v, ok := f.gitFaits[cle]
	if !ok {
		v = &sync.Mutex{}
		f.gitFaits[cle] = v
	}
	f.mu.Unlock()
	v.Lock()
	defer v.Unlock()
	return f.gitUn(e, depot, archive)
}

func (f *Fermeture) gitUn(e commun.Entree, depot string, archive bool) (commun.Entree, error) {
	commit := commun.Val(e.Commit)
	nom := reNonNom.ReplaceAllString(strings.TrimSuffix(strings.Trim(commun.Decouper(depot).Path, "/"), ".git"), "-")
	rel := "git/" + nom + "-" + commit + ".git.tar"
	if archive {
		rel = "git/" + nom + "-" + commit + ".tar"
		e.Hashes = nil // composer : le sha1 du verrou est celui du zip de la distribution, non vérifié ici
	}
	purl := commun.Purl(e)
	f.mu.Lock()
	if s, ok := f.vus[rel]; ok {
		for _, x := range f.Fichiers {
			if x.Chemin == rel {
				x.Purls = commun.Ensemble(append(x.Purls, purl))
			}
		}
		if n, ok := f.GitNotes[rel]; ok {
			e.Note = &n
		}
		f.mu.Unlock()
		e.SHA256 = &s
		return e, nil
	}
	f.mu.Unlock()
	if !strings.HasPrefix(f.Git, "/") {
		return commun.Entree{}, commun.Refuser("git : chemin non absolu : %s", f.Git)
	}
	d := filepath.Join(f.Sortie, "tmp-git", empreinte.SHA256([]byte(depot + commit + map[bool]string{true: "True", false: "False"}[archive]))[:16])
	if err := os.MkdirAll(d, 0o755); err != nil {
		return commun.Entree{}, err
	}
	defer os.RemoveAll(d)
	env := []string{"PATH=/usr/bin:/bin", "HOME=" + f.Sortie, "GIT_CONFIG_NOSYSTEM=1", "GIT_CONFIG_GLOBAL=/dev/null",
		"GIT_TERMINAL_PROMPT=0", "GIT_ALLOW_PROTOCOL=https", "LC_ALL=C"}
	lancer := func(entree []byte, args ...string) ([]byte, []byte, int, error) {
		ctx, fin := context.WithTimeout(context.Background(), 600*time.Second)
		defer fin()
		c := exec.CommandContext(ctx, f.Git, append([]string{"-c", "core.hooksPath=/dev/null", "-C", d}, args...)...)
		c.Env = env
		if entree != nil {
			c.Stdin = bytes.NewReader(entree)
		}
		var so, se bytes.Buffer
		c.Stdout, c.Stderr = &so, &se
		err := c.Run()
		code := 0
		if err != nil {
			if x, ok := err.(*exec.ExitError); ok {
				code = x.ExitCode()
			} else {
				return nil, nil, 0, commun.Refuser("git absent : %s", f.Git)
			}
		}
		return so.Bytes(), se.Bytes(), code, nil
	}
	git := func(entree []byte, args ...string) ([]byte, error) {
		so, se, code, err := lancer(entree, args...)
		if err != nil {
			return nil, err
		}
		if code != 0 {
			return nil, commun.Refuser("git %s : %s", args[0], strings.TrimSpace(fin(strings.ToValidUTF8(string(se), "�"), 160)))
		}
		return so, nil
	}
	if _, err := git(nil, "init", "-q", "--bare"); err != nil {
		return commun.Entree{}, err
	}
	// reprise sur erreur de transport seulement ; jamais sur une référence refusée ou un commit inattendu
	for essai := 0; essai < 3; essai++ {
		_, se, code, err := lancer(nil, "fetch", "-q", "--depth", "1", depot, commit)
		if err != nil {
			return commun.Entree{}, err
		}
		if code == 0 {
			break
		}
		s := strings.ToValidUTF8(string(se), "�")
		if essai == 2 || !reTransport.MatchString(s) {
			return commun.Entree{}, commun.Refuser("git fetch : %s", strings.TrimSpace(fin(s, 160)))
		}
	}
	h, err := git(nil, "rev-parse", "FETCH_HEAD")
	if err != nil {
		return commun.Entree{}, err
	}
	if strings.TrimSpace(string(h)) != commit {
		return commun.Entree{}, commun.Refuser("git : commit inattendu pour %s", depot)
	}
	objets, liens, err := depotgit.Objets(func(entree []byte, args ...string) ([]byte, error) { return git(entree, args...) }, commit)
	if err != nil {
		return commun.Entree{}, err
	}
	var b []byte
	if archive {
		if b, err = git(nil, "archive", "--format=tar", "--prefix=source/", commit); err != nil {
			return commun.Entree{}, err
		}
	} else {
		b = depotgit.Tar(objets, commit)
	}
	s, err := f.Ecrire(rel, b, depot, []string{"commit", "objets recalculés"}, []string{purl})
	if err != nil {
		return commun.Entree{}, err
	}
	if liens > 0 {
		n := itoa(liens) + " sous-modules non rapatriés"
		f.mu.Lock()
		f.GitNotes[rel] = n
		f.mu.Unlock()
		e.Note = &n
	}
	e.SHA256 = &s
	return e, nil
}

func fin(s string, n int) string {
	r := []rune(s)
	if len(r) > n {
		return string(r[len(r)-n:])
	}
	return s
}

func itoa(n int) string { return strconv.Itoa(n) }

func fmtInt(n int) string { return strconv.Itoa(n) }

var (
	reGitPlus   = regexp.MustCompile(`^git\+`)
	reGithubCrt = regexp.MustCompile(`^github:`)
	reSchemaG   = regexp.MustCompile(`^(?:https?|ssh|git)://(?:[^@/]+@)?`)
	reSCP       = regexp.MustCompile(`^[^@/:]+@([^:]+):`)
	reCourt     = regexp.MustCompile(`^[a-z0-9_.\-]+/[a-z0-9_.\-]+$`)
	reNomRef    = regexp.MustCompile(`^[A-Za-z0-9._][A-Za-z0-9._/\-]{0,200}$`)
	reCargoGit  = regexp.MustCompile(`"git\+([^"?#]+)\?([^"#]*)#([0-9a-f]{40})"`)
	reGemRef    = regexp.MustCompile(`(?m)^  (remote|revision|branch|tag|ref): ([^` + commun.BlancPy + `]+)$`)
)

// NormDepot suit norm_depot : hôte/chemin, en minuscules, sans .git (formes courtes de npm comprises).
func NormDepot(d string) string {
	d = strings.ToLower(commun.StripPy(d))
	d = reGitPlus.ReplaceAllString(d, "")
	d = reGithubCrt.ReplaceAllString(d, "github.com/")
	d = reSchemaG.ReplaceAllString(d, "")
	d = reSCP.ReplaceAllString(d, "$1/")
	if reCourt.MatchString(d) {
		d = "github.com/" + d
	}
	return strings.TrimSuffix(strings.TrimRight(d, "/"), ".git")
}

// parseQSL suit urllib.parse.parse_qsl (valeurs vides ôtées, « + » en espace).
func parseQSL(q string) [][2]string {
	var r [][2]string
	for _, x := range strings.Split(q, "&") {
		if x == "" {
			continue
		}
		k, v, ok := strings.Cut(x, "=")
		if !ok || v == "" {
			continue
		}
		r = append(r, [2]string{commun.Unquote(strings.ReplaceAll(k, "+", " ")), commun.Unquote(strings.ReplaceAll(v, "+", " "))})
	}
	return r
}

// References suit references : {adresse https: {nom: commit}} des noms de branche ou d'étiquette donnés pour un
// commit rapatrié par Cargo.lock, Gemfile.lock et package.json. Rien n'est deviné.
func References(src string, faits []commun.Entree) (*valeur.Objet, error) {
	voulus := map[string]map[string]string{}
	for _, e := range faits {
		if e.Source == "git" && e.Commit != nil && e.Type != "composer" && e.Depot != nil {
			k := NormDepot(*e.Depot)
			if voulus[k] == nil {
				voulus[k] = map[string]string{}
			}
			voulus[k][*e.Commit] = HTTPSDe(*e.Depot)
		}
	}
	r := valeur.NouvelObjet() // {adresse: {nom: commit}}, dans l'ordre de rencontre
	ajouter := func(depot, nom, commit string) error {
		u := voulus[NormDepot(depot)][commit]
		if u == "" || !reNomRef.MatchString(nom) || strings.Contains(nom, "..") || strings.HasSuffix(nom, ".lock") || strings.HasSuffix(nom, "/") || commun.EstCommit(nom) {
			return nil
		}
		if !r.A(u) {
			r.Ajouter(u, valeur.NouvelObjet())
		}
		o := r.Get(u).(*valeur.Objet)
		if c, ok := o.Lire(nom); ok && c != commit {
			return commun.Refuser("référence %s de %s vers deux commits", nom, u)
		} else if !ok {
			o.Ajouter(nom, commit)
		}
		return nil
	}
	if len(voulus) == 0 {
		return r, nil
	}
	cargo := commun.RGlob(src, "Cargo.lock")
	commun.TrierChemins(cargo)
	for _, f := range cargo {
		t, err := commun.Texte(f)
		if err != nil {
			return nil, err
		}
		for _, m := range reCargoGit.FindAllStringSubmatch(t, -1) {
			for _, kv := range parseQSL(m[2]) {
				if kv[0] == "branch" || kv[0] == "tag" || kv[0] == "rev" {
					if err := ajouter(m[1], kv[1], m[3]); err != nil {
						return nil, err
					}
				}
			}
		}
	}
	gems := commun.RGlob(src, "Gemfile.lock")
	commun.TrierChemins(gems)
	for _, f := range gems {
		t, err := commun.Texte(f)
		if err != nil {
			return nil, err
		}
		for _, bloc := range blocsGemfile(t) {
			if !strings.HasPrefix(bloc, "GIT\n") {
				continue
			}
			c := map[string]string{}
			for _, m := range reGemRef.FindAllStringSubmatch(bloc, -1) {
				c[m[1]] = m[2]
			}
			for _, k := range []string{"branch", "tag", "ref"} {
				_, a := c[k]
				_, b := c["remote"]
				_, d := c["revision"]
				if a && b && d {
					if err := ajouter(c["remote"], c[k], c["revision"]); err != nil {
						return nil, err
					}
				}
			}
		}
	}
	pjs := commun.RGlob(src, "package.json")
	commun.TrierChemins(pjs)
	for _, f := range pjs {
		if commun.A(commun.Parties(f), "node_modules") {
			continue
		}
		t, err := commun.Texte(f)
		if err != nil {
			continue
		}
		v, err := commun.LireJSON(t)
		if err != nil {
			continue
		}
		d, ok := v.(*valeur.Objet)
		if !ok {
			continue
		}
		for _, k := range []string{"dependencies", "devDependencies", "optionalDependencies", "peerDependencies"} {
			o, ok := d.Get(k).(*valeur.Objet)
			if !ok {
				continue
			}
			for _, n := range o.Cles() {
				s, ok := o.Get(n).(string)
				if !ok || !strings.Contains(s, "#") {
					continue
				}
				depot, nom, _ := strings.Cut(s, "#")
				commits := voulus[NormDepot(depot)]
				if len(commits) == 1 && !strings.HasPrefix(nom, "semver:") {
					for c := range commits {
						if err := ajouter(depot, nom, c); err != nil {
							return nil, err
						}
					}
				}
			}
		}
	}
	return r, nil
}

// blocsGemfile suit re.split(r"\n(?=\S)", t).
func blocsGemfile(t string) []string {
	var r []string
	debut := 0
	for i := 0; i < len(t); i++ {
		if t[i] != '\n' || i+1 >= len(t) {
			continue
		}
		suivant := []rune(t[i+1 : min(len(t), i+5)])
		if len(suivant) > 0 && !commun.EstBlancPy(suivant[0]) {
			r = append(r, t[debut:i])
			debut = i + 1
		}
	}
	return append(r, t[debut:])
}

// ConfigServi est la configuration d'un dépôt servi à la construction.
const ConfigServi = depotgit.ConfigDepot + "[gc]\n\tauto = 0\n[uploadpack]\n\tallowAnySHA1InWant = true\n\tallowFilter = true\n"

// Deballer suit deballer : à la construction, un dépôt nu par adresse depuis les .git.tar de la fermeture (sha256 et
// objets recontrôlés), références posées, puis le réglage git (insteadOf, file seulement). Renvoie le chemin du réglage.
func Deballer(sortie, dest string) (string, error) {
	t, err := os.ReadFile(filepath.Join(sortie, "fermeture.json"))
	if err != nil {
		return "", err
	}
	v, err := commun.LireJSON(string(t))
	if err != nil {
		return "", err
	}
	fj, _ := v.(*valeur.Objet)
	fs, _ := fj.Get("fichiers").([]any)
	type depot struct {
		g       string
		commits []string
	}
	depots := map[string]*depot{}
	re := regexp.MustCompile(`^git/(.+)-([0-9a-f]{40})\.git\.tar$`)
	type fichierJ struct{ chemin, url, sha string }
	var tous []fichierJ
	for _, x := range fs {
		o, _ := x.(*valeur.Objet)
		c, _ := o.Get("chemin").(string)
		u, _ := o.Get("url").(string)
		s, _ := o.Get("sha256").(string)
		tous = append(tous, fichierJ{c, u, s})
	}
	sort.Slice(tous, func(i, j int) bool { return tous[i].chemin < tous[j].chemin })
	for _, x := range tous {
		m := re.FindStringSubmatch(x.chemin)
		if m == nil {
			continue
		}
		b, err := os.ReadFile(filepath.Join(sortie, "deps", filepath.FromSlash(x.chemin)))
		if err != nil {
			return "", err
		}
		if empreinte.SHA256(b) != x.sha {
			return "", commun.Refuser("%s : sha256 différent de fermeture.json", x.chemin)
		}
		d, ok := depots[x.url]
		if !ok {
			d = &depot{g: filepath.Join(dest, m[1]+".git")}
			depots[x.url] = d
		}
		d.commits = append(d.commits, m[2])
		objets, err := depotgit.LireTar(b)
		if err != nil {
			return "", err
		}
		for n, o := range objets {
			p := filepath.Join(d.g, "objects", n[:2], n[2:])
			if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
				return "", err
			}
			brut := append([]byte(o.Genre+" "+fmtInt(len(o.Contenu))+"\x00"), o.Contenu...)
			if err := os.WriteFile(p, depotgit.DeflateStocke(brut), 0o644); err != nil {
				return "", err
			}
		}
	}
	refs, _ := fj.Get("references").(*valeur.Objet)
	cfg := "[safe]\n\tdirectory = *\n[protocol]\n\tallow = never\n[protocol \"file\"]\n\tallow = always\n"
	var urls []string
	for u := range depots {
		urls = append(urls, u)
	}
	sort.Strings(urls)
	for _, u := range urls {
		d := depots[u]
		for _, x := range []string{"refs/heads", "refs/tags", "refs/commits"} {
			if err := os.MkdirAll(filepath.Join(d.g, x), 0o755); err != nil {
				return "", err
			}
		}
		uniques := commun.Ensemble(d.commits)
		ecrire := func(p, s string) error { return os.WriteFile(filepath.Join(d.g, p), []byte(s), 0o644) }
		if err := ecrire("HEAD", d.commits[0]+"\n"); err != nil {
			return "", err
		}
		if err := ecrire("shallow", strings.Join(uniques, "\n")+"\n"); err != nil {
			return "", err
		}
		if err := ecrire("config", ConfigServi); err != nil {
			return "", err
		}
		for _, c := range uniques {
			if err := ecrire("refs/commits/"+c, c+"\n"); err != nil {
				return "", err
			}
		}
		if o, ok := refs.Get(u).(*valeur.Objet); ok {
			noms := o.Cles()
			sort.Strings(noms)
			for _, n := range noms {
				c, _ := o.Get(n).(string)
				for _, x := range []string{"refs/heads", "refs/tags"} {
					p := filepath.Join(d.g, x, filepath.FromSlash(n))
					if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
						return "", err
					}
					if err := os.WriteFile(p, []byte(c+"\n"), 0o644); err != nil {
						return "", err
					}
				}
			}
		}
		base := strings.TrimSuffix(u, ".git")
		ssh := regexp.MustCompile(`^https://([^/]+)/`).ReplaceAllString(base, "git@$1:")
		sshURL := regexp.MustCompile(`^https://`).ReplaceAllString(base, "ssh://git@")
		abs, _ := filepath.Abs(d.g)
		cfg += "[url \"file://" + commun.Quote(commun.Resoudre(abs), "/") + "\"]\n"
		for _, x := range []string{base, base + ".git", sshURL, sshURL + ".git", ssh, ssh + ".git"} {
			cfg += "\tinsteadOf = " + x + "\n"
		}
	}
	if err := os.MkdirAll(dest, 0o755); err != nil {
		return "", err
	}
	p := filepath.Join(dest, "gitconfig")
	return p, os.WriteFile(p, []byte(cfg), 0o644)
}
