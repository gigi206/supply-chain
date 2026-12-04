package reseau

import (
	"os"
	"path/filepath"
	"strings"

	"fermeture/internal/commun"
)

// AvecCache lit d'abord un dossier local rangé par hôte et chemin (<dossier>/<hôte>/<chemin>), en lecture seule, puis
// le réseau. Le cache n'est pas cru : l'adresse passe le même contrôle, et chaque fichier lu est vérifié par
// l'appelant contre le verrou, comme un fichier reçu du réseau. Une adresse avec requête ou fragment, ou dont le chemin
// remonte (« .. »), va toujours au réseau.
type AvecCache struct {
	Telechargeur
	Dossier string
}

// Get suit l'ordre cache puis réseau.
func (c AvecCache) Get(u, accept string) ([]byte, error) {
	if err := c.Controler(u); err != nil {
		return nil, err
	}
	a := commun.Decouper(u)
	if a.Query == "" && a.Fragment == "" && !commun.A(strings.Split(a.Path, "/"), "..") && a.Path != "" {
		p := filepath.Join(c.Dossier, a.Hote(), filepath.FromSlash(strings.TrimPrefix(a.Path, "/")))
		if i, err := os.Stat(p); err == nil && i.Mode().IsRegular() && i.Size() <= Taille {
			return os.ReadFile(p)
		}
	}
	return c.Telechargeur.Get(u, accept)
}
