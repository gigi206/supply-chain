package closure

import (
	"crypto/sha256"
	"encoding/hex"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"

	"closure/internal/common"
)

func TestPipWheelURL(t *testing.T) {
	for u, w := range map[string]bool{
		"https://files.pythonhosted.org/packages/aa/bb/x-1.0-py3-none-any.whl": true,
		"https://h/repository/p/packages/x/1.0/x-1.0-py3-none-any%2Ewhl":       true,
		"https://files.pythonhosted.org/packages/aa/bb/x-1.0.tar.gz":           false,
		// an index announcing a wheel whose URL is a source archive: the URL decides (PI-12)
		"https://h/repository/p/packages/x/1.0/x-1.0.tar.gz": false,
		"https://h/x.whl/x-1.0.zip":                          false,
	} {
		if PipWheelURL(u) != w {
			t.Errorf("%s: %v expected", u, w)
		}
	}
}

func TestPipTags(t *testing.T) {
	for name, w := range map[string]string{
		"cryptography-50.0.2-cp39-abi3-manylinux2014_x86_64.whl":                       "--implementation cp --python-version 3.9 --abi abi3 --platform manylinux2014_x86_64",
		"rfc8785-0.1.4-py3-none-any.whl":                                               "--implementation cp --python-version 3.13 --abi none --platform any",
		"cffi-2.0.0-pp311-pypy311_pp73-manylinux_2_17_x86_64.manylinux2014_x86_64.whl": "--implementation pp --python-version 3.11 --abi pypy311_pp73 --platform manylinux_2_17_x86_64 --platform manylinux2014_x86_64",
		"x-1.0-graalpy311-graalpy242_311_native-linux_x86_64.whl":                      "--implementation graalpy --python-version 3.11 --abi graalpy242_311_native --platform linux_x86_64",
		"x-1.0-1build-cp313-cp313-win_amd64.whl":                                       "--implementation cp --python-version 3.13 --abi cp313 --platform win_amd64",
		"x-1.0-py2.py3-none-any.whl":                                                   "--implementation cp --python-version 3.13 --abi none --platform any",
	} {
		r, err := pipTags(name)
		if err != nil || strings.Join(r, " ") != w {
			t.Errorf("%s: %v %v", name, r, err)
		}
	}
	for _, name := range []string{"x-py3-none-any.whl", "a-b-c-d-e-f-g.whl", "x-1.0-py3-none-.whl", "x-1.0-zz-none-any.whl", "x-1.0-py3-no$e-any.whl"} {
		if _, err := pipTags(name); err == nil {
			t.Errorf("%s: refusal expected", name)
		}
	}
}

func TestPipLine(t *testing.T) {
	e := common.Entry{Name: "rfc8785", Hashes: common.Digests{{Alg: "sha256", Hex: "ab"}, {Alg: "md5", Hex: "cd"}}}
	u := "https://files.pythonhosted.org/packages/aa/rfc8785-0.1.4-py3-none-any.whl"
	line, tags, name, err := pipLine(e, u)
	if err != nil || line != "rfc8785 @ "+u+" --hash=sha256:ab" || name != "rfc8785-0.1.4-py3-none-any.whl" || len(tags) != 8 {
		t.Fatalf("%q %v %q %v", line, tags, name, err)
	}
	for _, c := range []struct{ u, part string }{
		{u + "?x=1", "without query"},
		{u + "#sha256=ab", "without query"},
		{"https://l:p@files.pythonhosted.org/packages/aa/rfc8785-0.1.4-py3-none-any.whl", "credentials"},
		{"http://files.pythonhosted.org/packages/aa/rfc8785-0.1.4-py3-none-any.whl", "must be https"},
		{"https://127.0.0.1:18443/repository/p/packages/rfc8785-0.1.4-py3-none-any.whl", "IP address"},
		{"https://[::1]:18443/repository/p/packages/rfc8785-0.1.4-py3-none-any.whl", "IP address"},
		{"https://h/p/rfc8785-0.1.4-py3-none-any.whl%0A--index-url%20x.whl", "unreadable wheel name"},
		{"https://h/p/rfc8785 x-0.1.4-py3-none-any.whl", "blank"},
		{"https://h/p/rfc8785-0.1.4-py3-none-any.whl\n", "blank"},
		{"https://h/p/rfc8785-py3-none-any.whl", "unreadable wheel name"},
	} {
		if _, _, _, err := pipLine(e, c.u); err == nil {
			t.Errorf("%q: refusal expected", c.u)
		} else {
			refusal(t, err, c.part)
		}
	}
	if _, _, _, err := pipLine(common.Entry{Name: "x --index-url y", Hashes: e.Hashes}, u); err == nil {
		t.Error("project name: refusal expected")
	}
	_, _, _, err = pipLine(common.Entry{Name: "rfc8785", Hashes: common.Digests{{Alg: "md5", Hex: "cd"}}}, u)
	refusal(t, err, "no sha256")
}

func TestPipNetrc(t *testing.T) {
	s, err := pipNetrc("Nexus.example", "canari-login", `#a b"c\d`)
	if err != nil || s != `machine nexus.example login "canari-login" password "#a b\"c\\d"`+"\n" {
		t.Fatalf("%q %v", s, err)
	}
	for _, c := range [][2]string{{"canari-l", "canari-m\nb"}, {"canari-l", ""}, {"", "canari-m2"}, {"canari-l\x01", "canari-m3"}} {
		if _, err := pipNetrc("h", c[0], c[1]); err == nil {
			t.Errorf("%q: refusal expected", c)
		} else if strings.Contains(err.Error(), c[1]) && c[1] != "" {
			t.Errorf("the value appears in the refusal: %v", err)
		}
	}
}

// fakePython writes a python3 that answers --version with v and, for a download, runs body (sh, $out: the -d directory).
func fakePython(t *testing.T, v, body string) string {
	t.Helper()
	d := filepath.Join(t.TempDir(), "bin")
	if err := os.MkdirAll(d, 0o755); err != nil {
		t.Fatal(err)
	}
	p := filepath.Join(d, "python3")
	s := "#!/bin/sh\nfor a; do case $a in --version) echo '" + v + "'; exit 0;; esac; done\nout=\nprev=\nfor a; do [ \"$prev\" = -d ] && out=$a; prev=$a; done\n" + body + "\n"
	if err := os.WriteFile(p, []byte(s), 0o755); err != nil {
		t.Fatal(err)
	}
	return p
}

func TestFindPython(t *testing.T) {
	t.Setenv("CLOSURE_PYTHON", "python3")
	_, _, err := FindPython(t.TempDir())
	refusal(t, err, "not an absolute path")
	d := t.TempDir()
	mise := filepath.Join(d, "mise")
	if err := os.WriteFile(mise, []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(mise, filepath.Join(d, "python3")); err != nil {
		t.Fatal(err)
	}
	t.Setenv("CLOSURE_PYTHON", filepath.Join(d, "python3"))
	_, _, err = FindPython(t.TempDir())
	refusal(t, err, "not a python3 binary (mise shim?)")
	t.Setenv("CLOSURE_PYTHON", fakePython(t, "pip 25.1.1 from /usr/lib/python3/dist-packages/pip (python 3.14)", "exit 1"))
	_, _, err = FindPython(t.TempDir())
	refusal(t, err, "only pip 26 is admitted")
	t.Setenv("CLOSURE_PYTHON", fakePython(t, "No module named pip", "exit 1"))
	_, _, err = FindPython(t.TempDir())
	refusal(t, err, "is not a python3 with pip")
	t.Setenv("CLOSURE_PYTHON", fakePython(t, "pip 26.0.1 from /x/pip (python 3.13)", "exit 1"))
	if l, v, err := FindPython(t.TempDir()); err != nil || filepath.Base(l) != "python3" || v != "pip 26.0.1 from /x/pip (python 3.13)" {
		t.Fatalf("%q %q %v", l, v, err)
	}
}

// pipNet admits every https URL and every file link (a proxied pip index).
type pipNet struct{}

func (pipNet) Get(u, accept string) ([]byte, error) {
	return nil, common.Refuse("no network in the test")
}
func (pipNet) Allowed(u string) bool                         { return true }
func (pipNet) Check(u string) error                          { return nil }
func (pipNet) Resolve(indexURL, href string) (string, error) { return href, nil }
func (pipNet) Admitted(u string) bool                        { return true }

const pipV = "pip 26.0.1 from /x/pip (python 3.13)"

func TestPipWheel(t *testing.T) {
	content := "roue"
	h := sha256.Sum256([]byte(content))
	e := common.Entry{Type: "pypi", Name: "x", Version: common.S("1.0"), Source: "registry",
		Hashes: common.Digests{{Alg: "sha256", Hex: hex.EncodeToString(h[:])}}}
	u := "https://nexus.example/repository/p/packages/x/1.0/x-1.0-py3-none-any.whl"
	e.URL = common.S(u)
	// pip writes the wheel: written by closure under deps/pip, with the URL given to pip and its proof
	t.Setenv("CLOSURE_PYTHON", fakePython(t, pipV, "printf roue > \"$out/x-1.0-py3-none-any.whl\""))
	out := filepath.Join(t.TempDir(), "o")
	f := NewClosure(out, nil, true, Settings{}, pipNet{}, "")
	x, err := f.pypi(e)
	if err != nil || common.Val(x.SHA256) != e.Hashes[0].Hex || len(f.Files) != 1 || f.Files[0].Path != "pip/x-1.0-py3-none-any.whl" ||
		f.Files[0].URL != u || strings.Join(f.Files[0].Proof, ",") != "sha256" {
		t.Fatalf("%v %v", err, f.Files)
	}
	// a pip that writes another content: closure's own control refuses
	t.Setenv("CLOSURE_PYTHON", fakePython(t, pipV, "printf autre > \"$out/x-1.0-py3-none-any.whl\""))
	f = NewClosure(filepath.Join(t.TempDir(), "o"), nil, true, Settings{}, pipNet{}, "")
	_, err = f.pypi(e)
	refusal(t, err, "digest mismatch")
	// a pip that writes another name, or two files
	t.Setenv("CLOSURE_PYTHON", fakePython(t, pipV, "printf roue > \"$out/y.whl\""))
	f = NewClosure(filepath.Join(t.TempDir(), "o"), nil, true, Settings{}, pipNet{}, "")
	_, err = f.pypi(e)
	refusal(t, err, "expected the only file")
	// a failing pip: its output in the refusal
	t.Setenv("CLOSURE_PYTHON", fakePython(t, pipV, "echo 'ERROR: HTTP error 401 while getting'; exit 1"))
	f = NewClosure(filepath.Join(t.TempDir(), "o"), nil, true, Settings{}, pipNet{}, "")
	_, err = f.pypi(e)
	refusal(t, err, "HTTP error 401")
	// a source archive never goes to pip (closure's client: no network here)
	t.Setenv("CLOSURE_PYTHON", fakePython(t, pipV, "exit 1"))
	s := e
	s.URL = common.S("https://nexus.example/repository/p/packages/x/1.0/x-1.0.tar.gz")
	f = NewClosure(filepath.Join(t.TempDir(), "o"), nil, true, Settings{}, pipNet{}, "")
	_, err = f.pypi(s)
	refusal(t, err, "no network in the test")
}

func TestPipGuard(t *testing.T) {
	count := filepath.Join(t.TempDir(), "count")
	t.Setenv("CLOSURE_PYTHON", fakePython(t, pipV, "echo run >> "+count+"; exit 1"))
	f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, true, Settings{}, pipNet{}, "")
	f.pip.login, f.pip.password = "canari-login", "canari-faux"
	var wg sync.WaitGroup
	errs := make([]error, 3)
	for i := range 3 {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			n := string(rune('a' + i))
			u := "https://nexus.example/repository/p/packages/" + n + "/1.0/" + n + "-1.0-py3-none-any.whl"
			_, errs[i] = f.pypi(common.Entry{Type: "pypi", Name: n, Version: common.S("1.0"), Source: "registry", URL: common.S(u),
				Hashes: common.Digests{{Alg: "sha256", Hex: "00"}}})
		}(i)
	}
	wg.Wait()
	b, _ := os.ReadFile(count)
	if strings.Count(string(b), "run") != 1 {
		t.Fatalf("one pip run under credentials expected, got %q", b)
	}
	after := 0
	for _, err := range errs {
		if err != nil && strings.Contains(err.Error(), "not run with the proxy credentials, after the failure of") {
			after++
		} else if err != nil && strings.Contains(err.Error(), "canari-faux") {
			t.Fatalf("the password appears: %v", err)
		}
	}
	if after != 2 {
		t.Fatalf("two wheels refused by the guard expected: %v", errs)
	}
}
