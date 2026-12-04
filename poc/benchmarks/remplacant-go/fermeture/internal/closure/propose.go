package closure

import (
	"sync"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
	"closure/internal/network"
	"closure/internal/sbom"
	"closure/internal/value"
)

// Proposal: supplement to review, key (address or PURL) to digests.
type Proposal struct {
	Keys    []string
	Value   map[string]common.Digests
	Refusal []RefusalPurl
}

// Propose mirrors the oracle proposal step (fermer.py): for each entry without a digest, the one the registry publishes (trust on first
// use, stated as such); Maven .pom files and conan recipes: the file is fetched and hashed.
func Propose(src string, packages []lockfiles.Package, net network.Downloader) (Proposal, error) {
	src = common.Resolve(src)
	wasRead, err := Read(src, packages)
	if err != nil {
		return Proposal{}, err
	}
	f := NewClosure("", nil, false, Settings{}, net, "")
	var es []common.Entry
	for _, e := range wasRead.Entries {
		if (e.Source == "registry" || e.Source == "url") && len(e.Hashes) == 0 && e.Pattern != nil && *e.Pattern != common.Embedded {
			es = append(es, e)
		}
	}
	type res struct {
		pairs    [][2]any
		refusals *RefusalPurl
	}
	results := make([]res, len(es))
	sem := make(chan struct{}, 8)
	var wg sync.WaitGroup
	for i, e := range es {
		wg.Add(1)
		sem <- struct{}{}
		go func(i int, e common.Entry) {
			defer func() { <-sem; wg.Done() }()
			p, err := f.proposeOne(e)
			if err != nil {
				results[i] = res{refusals: &RefusalPurl{common.Purl(e), err.Error()}}
				return
			}
			results[i] = res{pairs: p}
		}(i, e)
	}
	wg.Wait()
	r := Proposal{Value: map[string]common.Digests{}}
	for _, x := range results {
		if x.refusals != nil {
			r.Refusal = append(r.Refusal, *x.refusals)
		}
		for _, p := range x.pairs {
			k := p[0].(string)
			if _, ok := r.Value[k]; !ok {
				r.Keys = append(r.Keys, k)
			}
			r.Value[k] = p[1].(common.Digests)
		}
	}
	return r, nil
}

func (f *Closure) proposeOne(e common.Entry) ([][2]any, error) {
	if e.Type == "conan" {
		bs, err := f.conanRecipe(e)
		if err != nil {
			return nil, err
		}
		var r [][2]any
		for _, n := range sortedKeys(bs) {
			r = append(r, [2]any{bs[n].url, common.Digests{{Alg: "sha256", Hex: digest.SHA256(bs[n].b)}}})
		}
		return r, nil
	}
	if common.Val(e.Pattern) == DerivedPom {
		b, err := f.Net.Get(common.Val(e.URL), "")
		if err != nil {
			return nil, err
		}
		return [][2]any{{supplementKey(e), common.Digests{{Alg: "sha256", Hex: digest.SHA256(b)}}}}, nil
	}
	if e.Source != "registry" || (e.Type == "npm" && e.URL != nil && *e.URL != "") {
		return nil, common.Refuse("no known registry for this entry")
	}
	var u string
	switch e.Type {
	case "gem":
		pf := sbom.GemPlatform(e)
		if pf == "" {
			pf = "ruby"
		}
		u = "https://rubygems.org/api/v2/rubygems/" + e.Name + "/versions/" + version(e) + ".json?platform=" + pf
	case "npm":
		u = "https://registry.npmjs.org/" + e.Name + "/" + version(e)
	case "pypi":
		u = "https://pypi.org/pypi/" + e.Name + "/" + version(e) + "/json"
	default:
		return nil, common.Refuse("no known registry for this entry")
	}
	b, err := f.Net.Get(u, "")
	if err != nil {
		return nil, err
	}
	v, err := common.ReadJSON(string(b))
	if err != nil {
		return nil, err
	}
	d, _ := v.(*value.Object)
	var h common.Digests
	switch e.Type {
	case "gem":
		s, ok := d.Get("sha").(string)
		if !ok {
			return nil, common.Refuse("'sha'")
		}
		h = common.Digests{{Alg: "sha256", Hex: s}}
	case "npm":
		dist, _ := d.Get("dist").(*value.Object)
		s, ok := dist.Get("integrity").(string)
		if !ok {
			return nil, common.Refuse("'integrity'")
		}
		if h, err = common.SRI(s); err != nil {
			return nil, err
		}
	case "pypi":
		urls, _ := d.Get("urls").([]any)
		for _, x := range urls {
			o, _ := x.(*value.Object)
			if o.Get("packagetype") == "sdist" {
				dg, _ := o.Get("digests").(*value.Object)
				if s, ok := dg.Get("sha256").(string); ok {
					h = common.Digests{{Alg: "sha256", Hex: s}}
					break
				}
			}
		}
		if h == nil {
			return nil, common.Refuse("no source archive")
		}
	}
	return [][2]any{{supplementKey(e), h}}, nil
}

// ReadSupplement reads a reviewed supplement: {address or purl: {alg: hex}}, each digest checked.
func ReadSupplement(f string) (map[string]common.Digests, error) {
	t, err := common.Text(f)
	if err != nil {
		return nil, err
	}
	v, err := common.ReadJSON(t)
	if err != nil {
		return nil, err
	}
	d, err := common.IsDict(v, "supplement")
	if err != nil {
		return nil, err
	}
	r := map[string]common.Digests{}
	for _, k := range d.Keys() {
		o, err := common.IsDict(d.Get(k), "supplement, "+k)
		if err != nil {
			return nil, err
		}
		var h common.Digests
		for _, a := range o.Keys() {
			s, _ := o.Get(a).(string)
			x, err := common.HexDigest(a, s)
			if err != nil {
				return nil, err
			}
			h = h.Merge(x)
		}
		r[k] = h
	}
	return r, nil
}
