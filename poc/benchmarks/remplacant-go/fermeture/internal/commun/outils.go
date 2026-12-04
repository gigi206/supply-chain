package commun

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"unicode/utf8"

	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/pyrepr"
	"fermeture/internal/valeur"
)

// Tailles hexadécimales des algorithmes admis.
var Tailles = map[string]int{"md5": 32, "sha1": 40, "sha224": 56, "sha256": 64, "sha384": 96, "sha512": 128,
	"sha3_224": 56, "sha3_256": 64, "sha3_384": 96, "sha3_512": 128}

var reHex = regexp.MustCompile(`^[0-9a-f]+$`)

// NormAlg suit hexa : minuscules, « sha3- » en « sha3_ », « sha- » sans tiret.
func NormAlg(alg string) string {
	a := strings.ToLower(alg)
	a = strings.ReplaceAll(a, "sha3-", "sha3_")
	return strings.ReplaceAll(a, "sha-", "sha")
}

// Hexa contrôle une empreinte hexadécimale ; renvoie {alg: h}.
func Hexa(alg, h string) (Empreintes, error) {
	a := NormAlg(alg)
	n, ok := Tailles[a]
	if !ok || !reHex.MatchString(h) || len(h) != n {
		return nil, Refuser("empreinte illisible : %s:%s", a, pyrepr.Chaine(h))
	}
	return Empreintes{{a, h}}, nil
}

var reSRI = regexp.MustCompile(`^(sha1|sha256|sha384|sha512)-([A-Za-z0-9+/]+={0,2})$`)

// SRI lit une chaîne SRI (une ou plusieurs empreintes).
func SRI(v string) (Empreintes, error) {
	var r Empreintes
	for _, x := range strings.Fields(v) {
		m := reSRI.FindStringSubmatch(x)
		if m == nil {
			return nil, Refuser("empreinte SRI illisible : %s", pyrepr.Chaine(v))
		}
		b, err := b64Strict(m[2])
		if err != nil {
			return nil, Refuser("empreinte SRI illisible : %s", pyrepr.Chaine(v))
		}
		d, err := Hexa(m[1], hex.EncodeToString(b))
		if err != nil {
			return nil, err
		}
		if old, ok := r.Get(d[0].Alg); ok && old != d[0].Hex {
			return nil, Refuser("deux empreintes %s différentes : %s", m[1], pyrepr.Chaine(v))
		}
		r = r.Poser(d[0].Alg, d[0].Hex)
	}
	return r, nil
}

// b64Strict suit base64.b64decode(validate=True) : bourrage exigé selon la longueur.
func b64Strict(s string) ([]byte, error) {
	if len(s)%4 != 0 {
		return nil, errors.New("longueur")
	}
	return base64.StdEncoding.Strict().DecodeString(s)
}

// B64Strict est exporté pour NuGet (contentHash).
func B64Strict(s string) ([]byte, error) { return b64Strict(s) }

// Texte lit un fichier en UTF-8 strict.
func Texte(f string) (string, error) {
	b, err := os.ReadFile(f)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return "", Refuser("fichier absent : %s", filepath.Base(f))
		}
		if pe, ok := err.(*os.PathError); ok && strings.Contains(pe.Err.Error(), "is a directory") {
			return "", Refuser("fichier absent : %s", filepath.Base(f))
		}
		return "", Refuser("%s : %v", filepath.Base(f), err)
	}
	if !utf8.Valid(b) {
		return "", Refuser("fichier non UTF-8 : %s", filepath.Base(f))
	}
	return string(b), nil
}

// LireJSON lit du JSON strict (clés en double refusées).
func LireJSON(t string) (any, error) {
	v, err := jsonstrict.Lire([]byte(t))
	if err != nil {
		var d jsonstrict.ErrDouble
		if errors.As(err, &d) {
			return nil, &Refus{Raison: err.Error()}
		}
		return nil, &Refus{Raison: err.Error()}
	}
	return v, nil
}

// EstDict exige un objet.
func EstDict(x any, quoi string) (*valeur.Objet, error) {
	o, ok := x.(*valeur.Objet)
	if !ok {
		return nil, Refuser("%s : dictionnaire attendu", quoi)
	}
	return o, nil
}

// DictOuVide : (x or {}) puis EstDict.
func DictOuVide(x any, quoi string) (*valeur.Objet, error) {
	if !valeur.Vrai(x) {
		return valeur.NouvelObjet(), nil
	}
	return EstDict(x, quoi)
}

// Resoudre suit Path.resolve() (os.path.realpath non strict de Python 3.13, recopié pas à pas) : les liens sont
// suivis composant par composant, même cassés ; un composant absent est gardé tel quel, et « .. » remonte le chemin
// déjà résolu.
func Resoudre(nom string) string {
	reste := strings.Split(nom, "/")
	for i, j := 0, len(reste)-1; i < j; i, j = i+1, j-1 {
		reste[i], reste[j] = reste[j], reste[i]
	}
	type part struct {
		nom    string
		marque bool // la cible d'un lien vient d'être résolue : la part suivante est le chemin du lien
	}
	pile := make([]part, len(reste))
	for i, x := range reste {
		pile[i] = part{nom: x}
	}
	compte := len(pile)
	chemin := "/"
	if !strings.HasPrefix(nom, "/") {
		chemin, _ = os.Getwd()
	}
	vus := map[string]*string{}
	for compte > 0 {
		x := pile[len(pile)-1]
		pile = pile[:len(pile)-1]
		if x.marque {
			lien := pile[len(pile)-1]
			pile = pile[:len(pile)-1]
			c := chemin
			vus[lien.nom] = &c
			continue
		}
		compte--
		if x.nom == "" || x.nom == "." {
			continue
		}
		if x.nom == ".." {
			chemin = chemin[:strings.LastIndex(chemin, "/")]
			if chemin == "" {
				chemin = "/"
			}
			continue
		}
		nouveau := chemin + "/" + x.nom
		if chemin == "/" {
			nouveau = "/" + x.nom
		}
		st, err := os.Lstat(nouveau)
		if err != nil {
			chemin = nouveau
			continue
		}
		if st.Mode()&os.ModeSymlink == 0 {
			chemin = nouveau
			continue
		}
		if v, ok := vus[nouveau]; ok {
			if v != nil {
				chemin = *v
				continue
			}
			chemin = nouveau // boucle de liens
			continue
		}
		cible, err := os.Readlink(nouveau)
		if err != nil {
			chemin = nouveau
			continue
		}
		if strings.HasPrefix(cible, "/") {
			chemin = "/"
		}
		vus[nouveau] = nil
		pile = append(pile, part{nom: nouveau}, part{marque: true})
		parts := strings.Split(cible, "/")
		for i := len(parts) - 1; i >= 0; i-- {
			pile = append(pile, part{nom: parts[i]})
		}
		compte += len(parts)
	}
	return chemin
}

// Joindre suit « Path(racine) / chemin » : un chemin absolu remplace la racine ; « .. » n'est pas réduit.
func Joindre(racine, chemin string) string {
	if strings.HasPrefix(chemin, "/") {
		return chemin
	}
	return strings.TrimRight(racine, "/") + "/" + chemin
}

// Dans renvoie racine/chemin résolu ; refuse un chemin absolu, une remontée ou un lien qui sort.
func Dans(racine, chemin string) (string, error) {
	r := Resoudre(racine)
	p := Resoudre(Joindre(r, chemin))
	if p != r && !strings.HasPrefix(p, r+"/") && r != "/" {
		return "", Refuser("chemin hors des sources : %s", pyrepr.Chaine(chemin))
	}
	return p, nil
}

// EstFichier dit si p est un fichier ordinaire (liens suivis).
func EstFichier(p string) bool {
	i, err := os.Stat(p)
	return err == nil && i.Mode().IsRegular()
}

// EstDossier dit si p est un dossier (liens suivis).
func EstDossier(p string) bool {
	i, err := os.Stat(p)
	return err == nil && i.IsDir()
}

// NomArchive lit nom et version d'une archive npm (package/package.json), sans extraction.
func NomArchive(f string) (*string, *string, error) {
	b, err := os.ReadFile(f)
	if err != nil {
		return nil, nil, Refuser("archive illisible : %s : %v", filepath.Base(f), err)
	}
	n, v, err := NomNpm(b)
	if err != nil {
		var r *Refus
		if errors.As(err, &r) && strings.HasPrefix(r.Raison, "package.json") {
			return nil, nil, err
		}
		return nil, nil, Refuser("archive illisible : %s : %v", filepath.Base(f), err)
	}
	return n, v, nil
}

// NomNpm lit name et version du package.json de premier niveau d'une archive npm (.tgz).
func NomNpm(b []byte) (*string, *string, error) {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return nil, nil, err
	}
	t := tar.NewReader(z)
	for {
		h, err := t.Next()
		if err == io.EOF {
			return nil, nil, nil
		}
		if err != nil {
			return nil, nil, err
		}
		if h.Typeflag == tar.TypeReg && strings.Count(h.Name, "/") == 1 && strings.HasSuffix(h.Name, "/package.json") && h.Size < 1<<20 {
			c, err := io.ReadAll(t)
			if err != nil {
				return nil, nil, err
			}
			if !utf8.Valid(c) {
				return nil, nil, errors.New("package.json non UTF-8")
			}
			v, err := LireJSON(string(c))
			if err != nil {
				return nil, nil, err
			}
			d, err := EstDict(v, "package.json")
			if err != nil {
				return nil, nil, err
			}
			n, _ := d.Get("name").(string)
			ver, _ := d.Get("version").(string)
			var pn, pv *string
			if d.Get("name") != nil {
				pn = &n
			}
			if d.Get("version") != nil {
				pv = &ver
			}
			return pn, pv, nil
		}
	}
}

var rePypi = regexp.MustCompile(`[-_.]+`)

// NomPypi normalise un nom Python (PEP 503).
func NomPypi(n string) string { return strings.ToLower(rePypi.ReplaceAllString(n, "-")) }

// Atteints renvoie les nœuds atteints depuis depart dans graphe.
func Atteints[K comparable](graphe map[K][]K, depart []K) map[K]bool {
	vus := map[K]bool{}
	pile := append([]K(nil), depart...)
	for len(pile) > 0 {
		n := pile[len(pile)-1]
		pile = pile[:len(pile)-1]
		if vus[n] {
			continue
		}
		vus[n] = true
		pile = append(pile, graphe[n]...)
	}
	return vus
}
