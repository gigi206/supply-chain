package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"
)

// lireCodes : codes.json du générateur, nom de politique -> règle. Chaque politique attendue doit être un fichier présent.
func lireCodes(dossier string) (map[string]Regle, []Regle, error) {
	b, err := os.ReadFile(filepath.Join(dossier, "codes.json"))
	if err != nil {
		return nil, nil, err
	}
	m := map[string]Regle{}
	d := json.NewDecoder(bytes.NewReader(b))
	d.DisallowUnknownFields()
	if err := d.Decode(&m); err != nil {
		return nil, nil, fmt.Errorf("codes.json : %w", err)
	}
	if len(m) == 0 {
		return nil, nil, fmt.Errorf("codes.json : aucune règle")
	}
	l := []Regle{}
	for n, x := range m {
		if x.Niveau != "refus" && x.Niveau != "avertissement" || !strings.Contains(x.Code, ".") {
			return nil, nil, fmt.Errorf("codes.json : règle %s illisible", n)
		}
		if i, err := os.Stat(filepath.Join(dossier, n+".yaml")); err != nil || !i.Mode().IsRegular() {
			return nil, nil, fmt.Errorf("politique absente : %s", n)
		}
		if x.Prealable != "" && !intouchable(m, x.Prealable) {
			return nil, nil, fmt.Errorf("codes.json : préalable de %s inconnu, ou qui peut être écarté", n)
		}
		l = append(l, x)
	}
	sort.Slice(l, func(i, j int) bool { return l[i].Code < l[j].Code })
	return m, l, nil
}

// intouchable : la règle existe, elle refuse et ne peut être écartée par un réglage.
func intouchable(m map[string]Regle, code string) bool {
	for _, x := range m {
		if x.Code == code {
			return x.Intouchable && x.Niveau == "refus" && x.Prealable == ""
		}
	}
	return false
}

type rapport struct {
	Summary map[string]int `json:"summary"`
	Results []struct {
		Policy  string `json:"policy"`
		Result  string `json:"result"`
		Message string `json:"message"`
		// Une exception de Kyverno peut faire ressortir une règle en « pass » : sa trace est ici, et la porte n'en admet aucune.
		Properties map[string]string `json:"properties"`
	} `json:"results"`
}

// lireRapport : un résultat par politique attendue, pass ou fail, et un bilan qui leur correspond. Tout le reste est une panne.
func lireRapport(sortie []byte, code int, codes map[string]Regle) (map[string][]string, error) {
	var r rapport
	if err := json.Unmarshal(sortie, &r); err != nil {
		return nil, fmt.Errorf("rapport illisible : %w", err)
	}
	termes, vus, n := map[string][]string{}, map[string]bool{}, map[string]int{}
	for _, x := range r.Results {
		g, ok := codes[x.Policy]
		if !ok || vus[x.Policy] {
			return nil, fmt.Errorf("résultat inattendu ou en double : %q", x.Policy)
		}
		vus[x.Policy] = true
		n[x.Result]++
		if _, ex := x.Properties["exceptions"]; ex {
			return nil, fmt.Errorf("%s : une exception de Kyverno a été appliquée", g.Code)
		}
		switch x.Result {
		case "pass":
		case "fail":
			var l []string
			if err := json.Unmarshal([]byte(x.Message), &l); err != nil || len(l) == 0 {
				return nil, fmt.Errorf("%s : termes illisibles", g.Code)
			}
			termes[g.Code] = l
		default:
			return nil, fmt.Errorf("%s : %s : %.200s", g.Code, x.Result, x.Message)
		}
	}
	if len(vus) != len(codes) {
		return nil, fmt.Errorf("%d résultats pour %d politiques", len(vus), len(codes))
	}
	for _, k := range []string{"pass", "fail", "warn", "error", "skip"} {
		if r.Summary[k] != n[k] {
			return nil, fmt.Errorf("bilan %v différent des résultats %v", r.Summary, n)
		}
	}
	if (code == 0) != (n["fail"] == 0) {
		return nil, fmt.Errorf("code %d incompatible avec %d refus", code, n["fail"])
	}
	return termes, nil
}

// kyverno : jugement d'une entrée JSON, environnement vide, aucune option d'exception, aucun accès au cluster.
func kyverno(ctx context.Context, binaire, dossier, entree string, codes map[string]Regle) (map[string][]string, error) {
	noms := []string{}
	for n := range codes {
		noms = append(noms, n)
	}
	sort.Strings(noms)
	args := []string{"apply"}
	for _, n := range noms {
		args = append(args, filepath.Join(dossier, n+".yaml"))
	}
	args = append(args, "--json", entree, "--policy-report", "--output-format", "json")
	maison, err := os.MkdirTemp("", "porte")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(maison)
	ctx, fin := context.WithTimeout(ctx, 2*time.Minute)
	defer fin()
	c := exec.CommandContext(ctx, binaire, args...)
	c.Env = []string{"PATH=/usr/bin:/bin", "HOME=" + maison, "KUBECONFIG=/dev/null"}
	var s, e bytes.Buffer
	c.Stdout, c.Stderr = &s, &e
	err = c.Run()
	if _, sorti := err.(*exec.ExitError); err != nil && !sorti {
		return nil, fmt.Errorf("kyverno : %w", err)
	}
	t, err := lireRapport(s.Bytes(), c.ProcessState.ExitCode(), codes)
	if err != nil {
		return nil, fmt.Errorf("%w ; %.200s", err, strings.TrimSpace(e.String()))
	}
	return t, nil
}
