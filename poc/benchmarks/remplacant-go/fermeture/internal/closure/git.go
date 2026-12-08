package closure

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

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/gitrepo"
	"closure/internal/value"
)

// Git dependencies: git is used without any workstation configuration, without hooks, without submodules, over https, at a
// full commit; each object reached is re-read and its name recomputed. Port of the git part of fermer.py.

var (
	reSSH       = regexp.MustCompile(`^ssh://git@|^git@([^:]+):`)
	reNonName   = regexp.MustCompile(`[^A-Za-z0-9._\-]`)
	reTransport = regexp.MustCompile(`(?i)could not resolve host|failed to connect|connection (?:reset|refused|timed out)|timed out|early eof|rpc failed|` +
		`unexpected disconnect|remote end hung up|gnutls|ssl|tls|transfer closed|recv failure|empty reply|http/2 stream|returned error: (?:5\d\d|429)`)
)

// DefaultGit: /usr/bin/git, or CLOSURE_GIT (absolute path); never a lookup in the PATH.
func DefaultGit() string {
	if g := os.Getenv("CLOSURE_GIT"); g != "" {
		return g
	}
	return "/usr/bin/git"
}

// HTTPSOf mirrors the oracle https conversion (fermer.py): ssh forms to https.
func HTTPSOf(repo string) string {
	return reSSH.ReplaceAllStringFunc(repo, func(m string) string {
		s := reSSH.FindStringSubmatch(m)
		if s[1] != "" {
			return "https://" + s[1] + "/"
		}
		return "https://"
	})
}

func (f *Closure) git(e common.Entry) (common.Entry, error) {
	if e.Repo == nil {
		return common.Entry{}, common.Refuse("git dependency without a URL")
	}
	repo := HTTPSOf(*e.Repo)
	if err := f.Net.Check(repo); err != nil {
		return common.Entry{}, err
	}
	archive := e.Type == "composer"
	key := repo + "\x00" + common.Val(e.Commit) + "\x00" + map[bool]string{true: "True", false: "False"}[archive]
	f.mu.Lock()
	v, ok := f.gitDone[key]
	if !ok {
		v = &sync.Mutex{}
		f.gitDone[key] = v
	}
	f.mu.Unlock()
	v.Lock()
	defer v.Unlock()
	return f.gitOne(e, repo, archive)
}

func (f *Closure) gitOne(e common.Entry, repo string, archive bool) (common.Entry, error) {
	commit := common.Val(e.Commit)
	name := reNonName.ReplaceAllString(strings.TrimSuffix(strings.Trim(common.URLSplit(repo).Path, "/"), ".git"), "-")
	rel := "git/" + name + "-" + commit + ".git.tar"
	if archive {
		rel = "git/" + name + "-" + commit + ".tar"
		e.Hashes = nil // composer: the lockfile's sha1 is that of the distribution zip, not verified here
	}
	purl := common.Purl(e)
	f.mu.Lock()
	if s, ok := f.seen[rel]; ok {
		if r := f.records[rel]; r != nil {
			r.Purls = common.SortedSet(append(r.Purls, purl))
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
		return common.Entry{}, common.Refuse("git: path not absolute: %s", f.Git)
	}
	d := filepath.Join(f.Output, "tmp-git", digest.SHA256([]byte(repo + commit + map[bool]string{true: "True", false: "False"}[archive]))[:16])
	if err := os.MkdirAll(d, 0o755); err != nil {
		return common.Entry{}, err
	}
	defer os.RemoveAll(d)
	env := []string{"PATH=/usr/bin:/bin", "HOME=" + f.Output, "GIT_CONFIG_NOSYSTEM=1", "GIT_CONFIG_GLOBAL=/dev/null",
		"GIT_TERMINAL_PROMPT=0", "GIT_ALLOW_PROTOCOL=https", "LC_ALL=C"}
	runGit := func(entry []byte, args ...string) ([]byte, []byte, int, error) {
		ctx, end := context.WithTimeout(context.Background(), 600*time.Second)
		defer end()
		c := exec.CommandContext(ctx, f.Git, append([]string{"-c", "core.hooksPath=/dev/null", "-C", d}, args...)...)
		c.Env = env
		if entry != nil {
			c.Stdin = bytes.NewReader(entry)
		}
		var so, se bytes.Buffer
		c.Stdout, c.Stderr = &so, &se
		err := c.Run()
		code := 0
		if err != nil {
			if x, ok := err.(*exec.ExitError); ok {
				code = x.ExitCode()
			} else {
				return nil, nil, 0, common.Refuse("git missing: %s", f.Git)
			}
		}
		return so.Bytes(), se.Bytes(), code, nil
	}
	git := func(entry []byte, args ...string) ([]byte, error) {
		so, se, code, err := runGit(entry, args...)
		if err != nil {
			return nil, err
		}
		if code != 0 {
			return nil, common.Refuse("git %s: %s", args[0], strings.TrimSpace(end(strings.ToValidUTF8(string(se), "�"), 160)))
		}
		return so, nil
	}
	if _, err := git(nil, "init", "-q", "--bare"); err != nil {
		return common.Entry{}, err
	}
	// retry on transport errors only; never on a refused reference or an unexpected commit
	for attempt := 0; attempt < 3; attempt++ {
		_, se, code, err := runGit(nil, "fetch", "-q", "--depth", "1", repo, commit)
		if err != nil {
			return common.Entry{}, err
		}
		if code == 0 {
			break
		}
		s := strings.ToValidUTF8(string(se), "�")
		if attempt == 2 || !reTransport.MatchString(s) {
			return common.Entry{}, common.Refuse("git fetch: %s", strings.TrimSpace(end(s, 160)))
		}
	}
	h, err := git(nil, "rev-parse", "FETCH_HEAD")
	if err != nil {
		return common.Entry{}, err
	}
	if strings.TrimSpace(string(h)) != commit {
		return common.Entry{}, common.Refuse("git: unexpected commit for %s", repo)
	}
	objects, links, err := gitrepo.Objects(func(entry []byte, args ...string) ([]byte, error) { return git(entry, args...) }, commit)
	if err != nil {
		return common.Entry{}, err
	}
	var b []byte
	if archive {
		if b, err = git(nil, "archive", "--format=tar", "--prefix=source/", commit); err != nil {
			return common.Entry{}, err
		}
	} else {
		b = gitrepo.Tar(objects, commit)
	}
	s, err := f.Write(rel, b, repo, []string{"commit", "objects recomputed"}, []string{purl})
	if err != nil {
		return common.Entry{}, err
	}
	if links > 0 {
		n := strconv.Itoa(links) + " submodules not fetched"
		f.mu.Lock()
		f.GitNotes[rel] = n
		f.mu.Unlock()
		e.Note = &n
	}
	e.SHA256 = &s
	return e, nil
}

func end(s string, n int) string {
	r := []rune(s)
	if len(r) > n {
		return string(r[len(r)-n:])
	}
	return s
}

var (
	reGitPlus   = regexp.MustCompile(`^git\+`)
	reGithubCrt = regexp.MustCompile(`^github:`)
	reSchemeG   = regexp.MustCompile(`^(?:https?|ssh|git)://(?:[^@/]+@)?`)
	reSCP       = regexp.MustCompile(`^[^@/:]+@([^:]+):`)
	reShort     = regexp.MustCompile(`^[a-z0-9_.\-]+/[a-z0-9_.\-]+$`)
	reRefName   = regexp.MustCompile(`^[A-Za-z0-9._][A-Za-z0-9._/\-]{0,200}$`)
	reCargoGit  = regexp.MustCompile(`"git\+([^"?#]+)\?([^"#]*)#([0-9a-f]{40})"`)
	reGemRef    = regexp.MustCompile(`(?m)^  (remote|revision|branch|tag|ref): ([^` + common.PyWhitespace + `]+)$`)
)

// NormRepo mirrors the oracle repository normalisation (fermer.py): host/path, lowercase, without .git (including npm's short forms).
func NormRepo(d string) string {
	d = strings.ToLower(common.StripPy(d))
	d = reGitPlus.ReplaceAllString(d, "")
	d = reGithubCrt.ReplaceAllString(d, "github.com/")
	d = reSchemeG.ReplaceAllString(d, "")
	d = reSCP.ReplaceAllString(d, "$1/")
	if reShort.MatchString(d) {
		d = "github.com/" + d
	}
	return strings.TrimSuffix(strings.TrimRight(d, "/"), ".git")
}

// parseQSL follows urllib.parse.parse_qsl (empty values dropped, "+" turned into a space).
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
		r = append(r, [2]string{common.Unquote(strings.ReplaceAll(k, "+", " ")), common.Unquote(strings.ReplaceAll(v, "+", " "))})
	}
	return r
}

// References mirrors the oracle references step (fermer.py): {https address: {name: commit}} of the branch or tag names given for a
// commit fetched through Cargo.lock, Gemfile.lock and package.json. Nothing is guessed.
func References(src string, doneSet []common.Entry) (*value.Object, error) {
	wantedSet := map[string]map[string]string{}
	for _, e := range doneSet {
		if e.Source == "git" && e.Commit != nil && e.Type != "composer" && e.Repo != nil {
			k := NormRepo(*e.Repo)
			if wantedSet[k] == nil {
				wantedSet[k] = map[string]string{}
			}
			wantedSet[k][*e.Commit] = HTTPSOf(*e.Repo)
		}
	}
	r := value.NewObject() // {address: {name: commit}}, in order of appearance
	add := func(repo, name, commit string) error {
		u := wantedSet[NormRepo(repo)][commit]
		if u == "" || !reRefName.MatchString(name) || strings.Contains(name, "..") || strings.HasSuffix(name, ".lock") || strings.HasSuffix(name, "/") || common.IsCommit(name) {
			return nil
		}
		if !r.A(u) {
			r.Add(u, value.NewObject())
		}
		o := r.Get(u).(*value.Object)
		if c, ok := o.Lookup(name); ok && c != commit {
			return common.Refuse("reference %s of %s points to two commits", name, u)
		} else if !ok {
			o.Add(name, commit)
		}
		return nil
	}
	if len(wantedSet) == 0 {
		return r, nil
	}
	cargo := common.RGlob(src, "Cargo.lock")
	common.SortPaths(cargo)
	for _, f := range cargo {
		t, err := common.Text(f)
		if err != nil {
			return nil, err
		}
		for _, m := range reCargoGit.FindAllStringSubmatch(t, -1) {
			for _, kv := range parseQSL(m[2]) {
				if kv[0] == "branch" || kv[0] == "tag" || kv[0] == "rev" {
					if err := add(m[1], kv[1], m[3]); err != nil {
						return nil, err
					}
				}
			}
		}
	}
	gems := common.RGlob(src, "Gemfile.lock")
	common.SortPaths(gems)
	for _, f := range gems {
		t, err := common.Text(f)
		if err != nil {
			return nil, err
		}
		for _, block := range gemfileBlocks(t) {
			if !strings.HasPrefix(block, "GIT\n") {
				continue
			}
			c := map[string]string{}
			for _, m := range reGemRef.FindAllStringSubmatch(block, -1) {
				c[m[1]] = m[2]
			}
			for _, k := range []string{"branch", "tag", "ref"} {
				_, a := c[k]
				_, b := c["remote"]
				_, d := c["revision"]
				if a && b && d {
					if err := add(c["remote"], c[k], c["revision"]); err != nil {
						return nil, err
					}
				}
			}
		}
	}
	pjs := common.RGlob(src, "package.json")
	common.SortPaths(pjs)
	for _, f := range pjs {
		if common.A(common.Parts(f), "node_modules") {
			continue
		}
		t, err := common.Text(f)
		if err != nil {
			continue
		}
		v, err := common.ReadJSON(t)
		if err != nil {
			continue
		}
		d, ok := v.(*value.Object)
		if !ok {
			continue
		}
		for _, k := range []string{"dependencies", "devDependencies", "optionalDependencies", "peerDependencies"} {
			o, ok := d.Get(k).(*value.Object)
			if !ok {
				continue
			}
			for _, n := range o.Keys() {
				s, ok := o.Get(n).(string)
				if !ok || !strings.Contains(s, "#") {
					continue
				}
				repo, name, _ := strings.Cut(s, "#")
				commits := wantedSet[NormRepo(repo)]
				if len(commits) == 1 && !strings.HasPrefix(name, "semver:") {
					for c := range commits {
						if err := add(repo, name, c); err != nil {
							return nil, err
						}
					}
				}
			}
		}
	}
	return r, nil
}

// gemfileBlocks suit re.split(r"\n(?=\S)", t).
func gemfileBlocks(t string) []string {
	var r []string
	start := 0
	for i := 0; i < len(t); i++ {
		if t[i] != '\n' || i+1 >= len(t) {
			continue
		}
		following := []rune(t[i+1 : min(len(t), i+5)])
		if len(following) > 0 && !common.IsPyWhitespace(following[0]) {
			r = append(r, t[start:i])
			start = i + 1
		}
	}
	return append(r, t[start:])
}

// ServedConfig is the configuration of a repository served at build time.
const ServedConfig = gitrepo.RepoConfig + "[gc]\n\tauto = 0\n[uploadpack]\n\tallowAnySHA1InWant = true\n\tallowFilter = true\n"

// Unpack mirrors the oracle unpack step (fermer.py): at build time, one bare repository per address from the closure's .git.tar files (sha256 and
// objects re-verified), references set, then the git settings (insteadOf, file only). Returns the path of the settings.
func Unpack(output, dest string) (string, error) {
	t, err := os.ReadFile(filepath.Join(output, "closure.json"))
	if err != nil {
		return "", err
	}
	v, err := common.ReadJSON(string(t))
	if err != nil {
		return "", err
	}
	fj, _ := v.(*value.Object)
	fs, _ := fj.Get("files").([]any)
	var all []gitFile
	for _, x := range fs {
		o, _ := x.(*value.Object)
		c, _ := o.Get("path").(string)
		u, _ := o.Get("url").(string)
		s, _ := o.Get("sha256").(string)
		all = append(all, gitFile{c, u, s})
	}
	refs, _ := fj.Get("references").(*value.Object)
	return unpackRepos(output, all, refs, dest)
}

// gitFile is a file of the closure as closure.json records it (path under deps/, address, sha256).
type gitFile struct{ pathname, url, sha string }

// unpackRepos builds one bare repository per address from the .git.tar files among all (sha256 and objects re-verified), sets
// the references, and writes the git settings (insteadOf, file only). Used by Unpack at build time and, during fetch, for the git
// dependencies cargo reads (chapter cargo, D-C2 « Clones de closure »).
func unpackRepos(output string, all []gitFile, refs *value.Object, dest string) (string, error) {
	type repo struct {
		g       string
		commits []string
	}
	repos := map[string]*repo{}
	re := regexp.MustCompile(`^git/(.+)-([0-9a-f]{40})\.git\.tar$`)
	sort.Slice(all, func(i, j int) bool { return all[i].pathname < all[j].pathname })
	for _, x := range all {
		m := re.FindStringSubmatch(x.pathname)
		if m == nil {
			continue
		}
		b, err := os.ReadFile(filepath.Join(output, "deps", filepath.FromSlash(x.pathname)))
		if err != nil {
			return "", err
		}
		if digest.SHA256(b) != x.sha {
			return "", common.Refuse("%s: sha256 differs from closure.json", x.pathname)
		}
		d, ok := repos[x.url]
		if !ok {
			d = &repo{g: filepath.Join(dest, m[1]+".git")}
			repos[x.url] = d
		}
		d.commits = append(d.commits, m[2])
		objects, err := gitrepo.ReadTar(b)
		if err != nil {
			return "", err
		}
		for n, o := range objects {
			p := filepath.Join(d.g, "objects", n[:2], n[2:])
			if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
				return "", err
			}
			raw := append([]byte(o.Kind+" "+strconv.Itoa(len(o.Content))+"\x00"), o.Content...)
			if err := os.WriteFile(p, gitrepo.DeflateStored(raw), 0o644); err != nil {
				return "", err
			}
		}
	}
	cfg := "[safe]\n\tdirectory = *\n[protocol]\n\tallow = never\n[protocol \"file\"]\n\tallow = always\n"
	var urls []string
	for u := range repos {
		urls = append(urls, u)
	}
	sort.Strings(urls)
	for _, u := range urls {
		d := repos[u]
		for _, x := range []string{"refs/heads", "refs/tags", "refs/commits"} {
			if err := os.MkdirAll(filepath.Join(d.g, x), 0o755); err != nil {
				return "", err
			}
		}
		unique := common.SortedSet(d.commits)
		write := func(p, s string) error { return os.WriteFile(filepath.Join(d.g, p), []byte(s), 0o644) }
		// HEAD names a branch on the locked commit rather than the commit itself: a clone then lands on a branch, which
		// clients that run "git pull" after cloning (yarn 1) need; the objects and the commit are unchanged.
		if err := write("refs/heads/closure-head", d.commits[0]+"\n"); err != nil {
			return "", err
		}
		if err := write("HEAD", "ref: refs/heads/closure-head\n"); err != nil {
			return "", err
		}
		if err := write("shallow", strings.Join(unique, "\n")+"\n"); err != nil {
			return "", err
		}
		if err := write("config", ServedConfig); err != nil {
			return "", err
		}
		for _, c := range unique {
			if err := write("refs/commits/"+c, c+"\n"); err != nil {
				return "", err
			}
		}
		if o, ok := refs.Get(u).(*value.Object); ok {
			names := o.Keys()
			sort.Strings(names)
			for _, n := range names {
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
		cfg += "[url \"file://" + common.Quote(common.Resolve(abs), "/") + "\"]\n"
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
