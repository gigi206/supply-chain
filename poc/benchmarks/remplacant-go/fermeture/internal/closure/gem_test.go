package closure

import (
	"crypto/sha256"
	"encoding/hex"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/common"
)

// gem fetch by the real gem (cadrage-bundler-binaire.md, decisions of 11/12/2026: « (a) gem fetch (Reco.) », « 1re seule
// puis groupes (Reco.) », « Corriger dans ce rejeu (Reco.) »).

func gemE(name, ver, platform string) common.Entry {
	f := name + "-" + ver
	if platform != "" {
		f += "-" + platform
	}
	h := sha256.Sum256([]byte(name))
	var props []string
	if platform != "" {
		props = []string{"binary"}
	}
	return common.Entry{Type: "gem", Name: name, Version: common.S(ver), Source: "registry", Props: props,
		URL: common.S("https://rubygems.org/downloads/" + f + ".gem"), Hashes: common.Digests{{Alg: "sha256", Hex: hex.EncodeToString(h[:])}}}
}

func TestIsGemByGem(t *testing.T) {
	if !IsGemByGem(gemE("rake", "13.4.2", "")) {
		t.Fatal("a registry gem goes to gem")
	}
	g := gemE("rake", "13.4.2", "")
	g.Source = "git"
	if IsGemByGem(g) {
		t.Fatal("a git gem stays with git")
	}
}

func TestGemItem(t *testing.T) {
	it, err := gemItemOf(gemE("nokogiri", "1.19.4", "x86_64-linux-gnu"))
	if err != nil || it.Name != "nokogiri" || it.Version != "1.19.4" || it.Platform != "x86_64-linux-gnu" ||
		it.File != "nokogiri-1.19.4-x86_64-linux-gnu.gem" || it.Source != "https://rubygems.org/" {
		t.Fatalf("%+v %v", it, err)
	}
	it, err = gemItemOf(gemE("rake", "13.4.2", ""))
	if err != nil || it.Platform != "ruby" || it.File != "rake-13.4.2.gem" {
		t.Fatalf("%+v %v", it, err)
	}
	// http://rubygems.org/ becomes https, as with closure's client
	e := gemE("mygem", "1.0", "")
	e.URL = common.S("http://rubygems.org/downloads/mygem-1.0.gem")
	if it, err = gemItemOf(e); err != nil || it.Source != "https://rubygems.org/" {
		t.Fatalf("%+v %v", it, err)
	}
	for _, c := range []struct {
		mod  func(*common.Entry)
		want string
	}{
		{func(e *common.Entry) { e.Name = "-x"; e.URL = common.S("https://rubygems.org/downloads/-x-1.0.gem") }, "gem name"},
		{func(e *common.Entry) {
			e.Version = common.S("1.0;x")
			e.URL = common.S("https://rubygems.org/downloads/mygem-1.0;x.gem")
		}, "gem version"},
		{func(e *common.Entry) { e.URL = common.S("https://rubygems.org/gems/mygem-1.0.gem") }, "not a downloads/ address"},
		{func(e *common.Entry) { e.URL = common.S("https://rubygems.org/downloads/other-1.0.gem") }, "does not name"},
		{func(e *common.Entry) { e.URL = common.S("https://rubygems.org/downloads/mygem-1.0-X;Y.gem") }, "gem platform"},
		{func(e *common.Entry) { e.URL = common.S("https://rubygems.org/downloads/mygem-1.0.gem?a=b") }, "query"},
	} {
		x := gemE("mygem", "1.0", "")
		c.mod(&x)
		_, err := gemItemOf(x)
		refusal(t, err, c.want)
	}
}

func TestGemRC(t *testing.T) {
	s, err := gemRC("https://rubygems.org/", "", "")
	if err != nil || s != ":sources:\n- https://rubygems.org/\n" {
		t.Fatalf("%q %v", s, err)
	}
	// the measured password of G5-P: escaped in the URL, so that gem unescapes it into the right header
	s, err = gemRC("https://127.0.0.1:18443/repository/rubygems-proxy/", "canari-login-7f3a", "canari/mdp@91bd:x%y")
	if err != nil || s != ":sources:\n- https://canari-login-7f3a:canari%2Fmdp%4091bd%3Ax%25y@127.0.0.1:18443/repository/rubygems-proxy/\n" {
		t.Fatalf("%q %v", s, err)
	}
	// "+" and the other sub-delims are escaped too: rubygems unescapes with CGI.unescape ("+" would become a space)
	s, err = gemRC("https://h/", "l+1", "a+b c$&=;,")
	if err != nil || s != ":sources:\n- https://l%2B1:a%2Bb%20c%24%26%3D%3B%2C@h/\n" {
		t.Fatalf("%q %v", s, err)
	}
	_, err = gemRC("https://h/", "l", "a\nb")
	refusal(t, err, "control character")
	if _, err = gemRC("https://h/", "l", "a\nb"); err != nil && strings.Contains(err.Error(), "a\nb") {
		t.Fatal("the password appears")
	}
}

func TestHideGemOutput(t *testing.T) {
	out := "Unable to download data from https://canari-login-7f3a:REDACTED@127.0.0.1:18443/repository/rubygems-proxy/ - 401 " +
		"(https://canari-login-7f3a:canari%2Fmdp%4091bd%3Ax%25y@h/x) canari/mdp@91bd:x%y canari-login-7f3a"
	s := hideGemOutput(out, "canari-login-7f3a", "canari/mdp@91bd:x%y")
	for _, x := range []string{"@", "canari-login-7f3a", "canari/mdp", "canari%2Fmdp", "91bd"} {
		if strings.Contains(s, x) {
			t.Fatalf("%q still holds %q", s, x)
		}
	}
	if !strings.Contains(s, "Unable to download data from") || !strings.Contains(s, "401") {
		t.Fatalf("the rest of the output is kept: %q", s)
	}
}

func TestGemSource(t *testing.T) {
	it, _ := gemItemOf(gemE("rake", "13.4.2", ""))
	// under the bundler proxy, rubygems.org is never read directly, whatever the downloader (a cache hides Target)
	if s := gemSource(it, "https://127.0.0.1:18443/repository/rubygems-proxy/"); s != "https://127.0.0.1:18443/repository/rubygems-proxy/" {
		t.Fatal(s)
	}
	if s := gemSource(it, ""); s != "https://rubygems.org/" {
		t.Fatal(s)
	}
	o := gemE("x", "1.0", "")
	o.URL = common.S("https://gems.example/downloads/x-1.0.gem")
	ito, _ := gemItemOf(o)
	if s := gemSource(ito, "https://p/"); s != "https://gems.example/" {
		t.Fatal(s)
	}
}

func TestGemGroups(t *testing.T) {
	its := []gemItem{{Source: "s", Platform: "ruby"}, {Source: "s", Platform: "ruby"}, {Source: "s", Platform: "x86_64-linux"},
		{Source: "s", Platform: "ruby"}, {Source: "t", Platform: "ruby"}}
	if g := fmtGroups(gemGroups(its, false)); g != "[0 1 3][2][4]" {
		t.Fatalf("%v", g)
	}
	// under credentials, the first invocation carries one gem only (decision « 1re seule puis groupes »)
	g := gemGroups(its, true)
	if fmtGroups(g) != "[0][1 3][2][4]" {
		t.Fatalf("%v", fmtGroups(g))
	}
}

func fmtGroups(g [][]int) string {
	var b strings.Builder
	for _, x := range g {
		b.WriteString("[")
		for i, n := range x {
			if i > 0 {
				b.WriteString(" ")
			}
			b.WriteString(string(rune('0' + n)))
		}
		b.WriteString("]")
	}
	return b.String()
}

// fakeGem makes a gem (a shell script: --version prints v; fetch runs body, with plat the --platform value) and a ruby.
func fakeGem(t *testing.T, v, body string) (string, string) {
	t.Helper()
	d := filepath.Join(t.TempDir(), "bin")
	if err := os.MkdirAll(d, 0o755); err != nil {
		t.Fatal(err)
	}
	g, r := filepath.Join(d, "gem"), filepath.Join(d, "ruby3.3")
	s := "#!/bin/sh\nfor a; do case $a in --version) echo '" + v + "'; exit 0;; esac; done\nplat=\nprev=\n" +
		"for a; do [ \"$prev\" = --platform ] && plat=$a; prev=$a; done\n" + body + "\n"
	if err := os.WriteFile(g, []byte(s), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(r, []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	return g, r
}

// writes every requested gem, its content being its name (the digest of gemE)
const gemWriteAll = `for a; do case $a in *:*) n=${a%%:*}; v=${a#*:}; if [ "$plat" = ruby ]; then f="$n-$v.gem"; else f="$n-$v-$plat.gem"; fi; printf "$n" > "$f";; esac; done`

func TestFindGem(t *testing.T) {
	rc := filepath.Join(t.TempDir(), "gemrc")
	old := gemSystemRC
	gemSystemRC = rc
	defer func() { gemSystemRC = old }()
	g, r := fakeGem(t, "4.0.18", "exit 1")
	t.Setenv("CLOSURE_RUBY", r)
	t.Setenv("CLOSURE_GEM", "gem")
	_, _, err := FindGem(t.TempDir())
	refusal(t, err, "not an absolute path")
	d := t.TempDir()
	mise := filepath.Join(d, "mise")
	if err := os.WriteFile(mise, []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(mise, filepath.Join(d, "gem")); err != nil {
		t.Fatal(err)
	}
	t.Setenv("CLOSURE_GEM", filepath.Join(d, "gem"))
	_, _, err = FindGem(t.TempDir())
	refusal(t, err, "not a gem script (mise shim?)")
	t.Setenv("CLOSURE_GEM", g)
	t.Setenv("CLOSURE_RUBY", mise)
	_, _, err = FindGem(t.TempDir())
	refusal(t, err, "not a ruby binary")
	t.Setenv("CLOSURE_RUBY", r)
	for _, v := range []string{"3.6.7", "3.7.2", "4.1.0"} { // 3.6.7: admitted before the host moved to 4.0.18 (owner, 18/12)
		other, _ := fakeGem(t, v, "exit 1")
		t.Setenv("CLOSURE_GEM", other)
		_, _, err = FindGem(t.TempDir())
		refusal(t, err, "only rubygems 4.0 is admitted (measured: 4.0.18)")
	}
	t.Setenv("CLOSURE_GEM", g)
	if err := os.WriteFile(rc, []byte(":ssl_verify_mode: 0\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	_, _, err = FindGem(t.TempDir())
	refusal(t, err, "system gemrc")
	if err := os.Remove(rc); err != nil {
		t.Fatal(err)
	}
	if l, v, err := FindGem(t.TempDir()); err != nil || filepath.Base(l) != "gem" || v != "4.0.18" {
		t.Fatalf("%q %q %v", l, v, err)
	}
}

func gemRun(t *testing.T, body string, login, password string, es ...common.Entry) (*Closure, gemDone, error) {
	t.Helper()
	g, r := fakeGem(t, "4.0.18", body)
	t.Setenv("CLOSURE_GEM", g)
	t.Setenv("CLOSURE_RUBY", r)
	old := gemSystemRC
	gemSystemRC = filepath.Join(t.TempDir(), "absent")
	t.Cleanup(func() { gemSystemRC = old })
	f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, pipNet{}, "")
	by := map[string]common.Entry{}
	for _, e := range es {
		by[gemKey(e)] = e
	}
	d, err := f.gemDownloads(by, Options{GemLogin: login, GemPassword: password, GemProxy: proxyIf(login)})
	return f, d, err
}

func TestGemDownloads(t *testing.T) {
	a, b, n := gemE("rake", "13.4.2", ""), gemE("zeitwerk", "2.8.2", ""), gemE("nokogiri", "1.19.4", "x86_64-linux-gnu")
	args := filepath.Join(t.TempDir(), "args")
	f, d, err := gemRun(t, "echo \"$@\" >> "+args+"\n"+gemWriteAll, "", "", a, b, n)
	if err != nil || len(d.written) != 3 || len(d.failed) != 0 || len(f.Files) != 3 {
		t.Fatalf("%v %v %v", err, d, f.Files)
	}
	for _, x := range f.Files {
		if !strings.HasPrefix(x.Path, "gem/") || !strings.Contains(x.URL, "/downloads/") {
			t.Fatalf("same path and address as closure's client: %+v", x)
		}
	}
	got, _ := os.ReadFile(args)
	lines := strings.Split(strings.TrimSpace(string(got)), "\n")
	// two invocations (ruby, then the platform), the sources never on the command line, suggestions off
	if len(lines) != 2 || !strings.HasPrefix(lines[0], "fetch rake:13.4.2 zeitwerk:2.8.2 --platform ruby --no-suggestions --config-file ") ||
		!strings.HasPrefix(lines[1], "fetch nokogiri:1.19.4 --platform x86_64-linux-gnu --no-suggestions --config-file ") ||
		strings.Contains(string(got), "rubygems.org") {
		t.Fatalf("%q", got)
	}
	// a gem that writes another content: closure's control refuses that entry only
	_, d, _ = gemRun(t, gemWriteAll+"\nprintf autre > rake-13.4.2.gem", "", "", a, b)
	if len(d.written) != 1 || !strings.Contains(d.failed[gemKey(a)], "digest mismatch") {
		t.Fatalf("%v", d)
	}
	// a file not asked for (the platform fallback of fetch_gems, G5-X): the whole invocation is refused
	_, d, _ = gemRun(t, gemWriteAll+"\nprintf x > rake-13.4.2-x86_64-linux.gem", "", "", a, b)
	if len(d.written) != 0 || !strings.Contains(d.failed[gemKey(b)], "unexpected file") {
		t.Fatalf("%v", d)
	}
	// a failing gem: the files it wrote and that are right are kept, the others refused with its output, credentials hidden
	_, d, _ = gemRun(t, "printf rake > rake-13.4.2.gem; echo 'ERROR: bad response Forbidden 403 (https://canari-login-7f3a:REDACTED@h/gems/zeitwerk-2.8.2.gem)'; exit 1",
		"canari-login-7f3a", "canari-mdp-91bd", a)
	if len(d.written) != 1 {
		t.Fatalf("%v", d)
	}
	_, d, _ = gemRun(t, "printf rake > rake-13.4.2.gem; echo 'ERROR: bad response Forbidden 403 (https://canari-login-7f3a:REDACTED@h/gems/zeitwerk-2.8.2.gem)'; exit 1",
		"", "", a, b)
	if len(d.written) != 1 || !strings.Contains(d.failed[gemKey(b)], "Forbidden 403") {
		t.Fatalf("%v", d)
	}
}

func TestGemGuard(t *testing.T) {
	count := filepath.Join(t.TempDir(), "count")
	a, b, n := gemE("rake", "13.4.2", ""), gemE("zeitwerk", "2.8.2", ""), gemE("nokogiri", "1.19.4", "x86_64-linux-gnu")
	_, d, _ := gemRun(t, "echo run >> "+count+"; echo 'bad response Unauthorized 401 (https://canari-login-7f3a:REDACTED@h/specs.4.8.gz) canari-mdp-91bd'; exit 2",
		"canari-login-7f3a", "canari-mdp-91bd", a, b, n)
	got, _ := os.ReadFile(count)
	if strings.Count(string(got), "run") != 1 {
		t.Fatalf("one gem run under credentials expected, got %q", got)
	}
	after := 0
	for _, why := range d.failed {
		if strings.Contains(why, "canari-mdp-91bd") || strings.Contains(why, "canari-login-7f3a") || strings.Contains(why, "@") {
			t.Fatalf("credentials shown: %q", why)
		}
		if strings.Contains(why, "not run with the proxy credentials, after the failure of") {
			after++
		}
	}
	if len(d.failed) != 3 || after != 2 {
		t.Fatalf("%v", d.failed)
	}
}

func TestGemRubyOnly(t *testing.T) {
	es := []common.Entry{gemE("rake", "13.4.2", ""), gemE("nokogiri", "1.19.4", "x86_64-linux-gnu"), {Type: "npm", Name: "x", Props: []string{"binary"}}}
	r := gemRubyOnly(es)
	if len(r) != 2 || r[0].Name != "rake" || r[1].Type != "npm" {
		t.Fatalf("%v", r)
	}
}

// proxyIf: with credentials, the test's sources (https://rubygems.org/, no Target in pipNet) count as the proxy's.
func proxyIf(login string) string {
	if login == "" {
		return ""
	}
	return "https://rubygems.org/"
}
