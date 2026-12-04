// Package reseau télécharge en https seulement, depuis les hôtes revus (liste de l'oracle et réglage relu),
// redirections comprises. Port de get() et controler_url() de fermer.py.
package reseau

import (
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"sort"
	"time"

	"fermeture/internal/commun"
	"fermeture/internal/pyrepr"
)

// Hotes revus (HOTES de fermer.py).
var Hotes = []string{"proxy.golang.org", "storage.googleapis.com", "registry.npmjs.org", "registry.yarnpkg.com", "npm.jsr.io", "pypi.org",
	"files.pythonhosted.org", "static.crates.io", "rubygems.org", "repo.maven.apache.org", "repo1.maven.org",
	"maven-central.storage-download.googleapis.com", "github.com", "codeload.github.com", "objects.githubusercontent.com",
	"release-assets.githubusercontent.com", "api.github.com", "center2.conan.io", "gitlab.com", "api.nuget.org"}

// Taille maximale d'un fichier reçu.
const Taille = 1 << 30

// Telechargeur est ce dont la fermeture a besoin du réseau ; les essais en donnent un faux.
type Telechargeur interface {
	Get(u, accept string) ([]byte, error)
	Admise(u string) bool
	Controler(u string) error
}

// Client est le téléchargeur réel.
type Client struct {
	hotes map[string]bool
	http  *http.Client
}

// Nouveau renvoie un client limité aux hôtes revus et à ceux du réglage.
func Nouveau(hotesEnPlus []string) *Client {
	h := map[string]bool{}
	for _, x := range append(append([]string(nil), Hotes...), hotesEnPlus...) {
		h[x] = true
	}
	c := &Client{hotes: h}
	t := &http.Transport{Proxy: http.ProxyFromEnvironment, DisableCompression: true, ForceAttemptHTTP2: true,
		DialContext: (&net.Dialer{Timeout: 60 * time.Second}).DialContext, TLSHandshakeTimeout: 60 * time.Second,
		ResponseHeaderTimeout: 60 * time.Second, MaxIdleConnsPerHost: 8}
	c.http = &http.Client{Transport: t, CheckRedirect: func(r *http.Request, via []*http.Request) error {
		if len(via) >= 10 {
			return errors.New("trop de redirections")
		}
		if err := c.Controler(r.URL.String()); err != nil {
			return errHorsListe
		}
		return nil
	}}
	return c
}

var errHorsListe = errors.New("hors liste")

// HotesTries renvoie les hôtes admis (pour le journal).
func (c *Client) HotesTries() []string {
	r := make([]string, 0, len(c.hotes))
	for h := range c.hotes {
		r = append(r, h)
	}
	sort.Strings(r)
	return r
}

// Controler suit controler_url : https, sans utilisateur, port 443 ou aucun, hôte revu.
func (c *Client) Controler(u string) error {
	a := commun.Decouper(u)
	p := a.Port()
	if a.Scheme != "https" || a.AUtilisateur() || (p != -1 && p != 443) || !c.hotes[a.Hote()] {
		return commun.Refuser("adresse hors de la liste revue : %s", pyrepr.Tronque(u, 160))
	}
	return nil
}

// Admise dit si u passerait le contrôle.
func (c *Client) Admise(u string) bool { return c.Controler(u) == nil }

// Get télécharge u. Trois essais sur erreur de transport, 5xx ou 429 ; un autre code HTTP est refusé tout de suite,
// avec son code. Une redirection hors de la liste est refusée sous l'adresse demandée.
func (c *Client) Get(u, accept string) ([]byte, error) {
	if err := c.Controler(u); err != nil {
		return nil, err
	}
	court := pyrepr.Tronque(u, 160)
	var dernier error
	for essai := 0; essai < 3; essai++ {
		req, err := http.NewRequest("GET", u, nil)
		if err != nil {
			return nil, commun.Refuser("%s : %v", court, err)
		}
		req.Header.Set("User-Agent", "fermeture")
		if accept != "" {
			req.Header.Set("Accept", accept)
		}
		resp, err := c.http.Do(req)
		if err != nil {
			var ue *url.Error
			if errors.As(err, &ue) && errors.Is(ue.Err, errHorsListe) {
				return nil, commun.Refuser("redirection hors de la liste revue depuis %s", court)
			}
			dernier = commun.Refuser("%s : %v", court, err)
			continue
		}
		if resp.StatusCode >= 300 {
			resp.Body.Close()
			r := commun.Refuser("%s : %d", court, resp.StatusCode)
			r.Code = resp.StatusCode
			if resp.StatusCode < 500 && resp.StatusCode != 429 {
				return nil, r
			}
			dernier = r
			continue
		}
		b, err := io.ReadAll(io.LimitReader(resp.Body, Taille+1))
		resp.Body.Close()
		if err != nil {
			dernier = commun.Refuser("%s : %v", court, err)
			continue
		}
		if len(b) > Taille {
			return nil, commun.Refuser("%s : trop gros", court)
		}
		return b, nil
	}
	if dernier == nil {
		dernier = fmt.Errorf("%s : échec", court)
	}
	return nil, dernier
}
