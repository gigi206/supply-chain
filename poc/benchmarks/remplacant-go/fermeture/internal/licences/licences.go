// Package licences lit les licences déclarées dans les archives déjà contrôlées (pièce S) : package.json (npm),
// Cargo.toml (crates), METADATA ou PKG-INFO (Python), métadonnées des gems, POM (Maven), nuspec (NuGet), en-tête rpm.
// Une licence est lue telle que déclarée, jamais détectée dans le texte : Go déclare rarement, et n'en a donc pas.
package licences

import (
	"archive/tar"
	"archive/zip"
	"bufio"
	"bytes"
	"compress/gzip"
	"encoding/binary"
	"io"
	"net/textproto"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/format/tomlstrict"
	"fermeture/internal/format/xmlarbre"
	"fermeture/internal/valeur"
)

// Taille maximale d'un fichier de métadonnées lu.
const maxMeta = 4 << 20

// Declarees renvoie les licences déclarées par le fichier chemin (relatif à deps/) de contenu b.
func Declarees(chemin string, b []byte) []string {
	switch {
	case strings.HasSuffix(chemin, ".tgz") && (strings.HasPrefix(chemin, "npm/") || strings.HasPrefix(chemin, "npm-url/")):
		return npm(b)
	case strings.HasSuffix(chemin, ".crate"):
		return cargo(b)
	case strings.HasSuffix(chemin, ".whl"):
		return wheel(b)
	case strings.HasPrefix(chemin, "pip/") && (strings.HasSuffix(chemin, ".tar.gz") || strings.HasSuffix(chemin, ".zip")):
		return sdist(chemin, b)
	case strings.HasSuffix(chemin, ".gem"):
		return gem(b)
	case strings.HasSuffix(chemin, ".pom"):
		return pom(b)
	case strings.HasSuffix(chemin, ".nupkg"):
		return nupkg(b)
	case strings.HasSuffix(chemin, ".rpm"):
		return rpm(b)
	}
	return nil
}

// membresTar appelle f pour chaque fichier ordinaire d'un tar (gzip si gz).
func membresTar(b []byte, gz bool, f func(nom string, lire func() []byte) bool) {
	var r io.Reader = bytes.NewReader(b)
	if gz {
		z, err := gzip.NewReader(r)
		if err != nil {
			return
		}
		r = z
	}
	t := tar.NewReader(r)
	for {
		h, err := t.Next()
		if err != nil {
			return
		}
		if h.Typeflag != tar.TypeReg || h.Size > maxMeta {
			continue
		}
		lire := func() []byte { c, _ := io.ReadAll(t); return c }
		if f(h.Name, lire) {
			return
		}
	}
}

func npm(b []byte) []string {
	var r []string
	membresTar(b, true, func(nom string, lire func() []byte) bool {
		if strings.Count(nom, "/") != 1 || !strings.HasSuffix(nom, "/package.json") {
			return false
		}
		v, err := commun.LireJSON(string(lire()))
		if err != nil {
			return true
		}
		d, _ := v.(*valeur.Objet)
		switch l := d.Get("license").(type) {
		case string:
			r = append(r, l)
		case *valeur.Objet:
			if t, ok := l.Get("type").(string); ok {
				r = append(r, t)
			}
		}
		if ls, ok := d.Get("licenses").([]any); ok && len(r) == 0 {
			for _, x := range ls {
				if o, ok := x.(*valeur.Objet); ok {
					if t, ok := o.Get("type").(string); ok {
						r = append(r, t)
					}
				} else if s, ok := x.(string); ok {
					r = append(r, s)
				}
			}
		}
		return true
	})
	return propres(r)
}

func cargo(b []byte) []string {
	var r []string
	membresTar(b, true, func(nom string, lire func() []byte) bool {
		if strings.Count(nom, "/") != 1 || !strings.HasSuffix(nom, "/Cargo.toml") {
			return false
		}
		d, err := tomlstrict.Lire(string(lire()))
		if err != nil {
			return true
		}
		p, _ := d.Get("package").(*valeur.Objet)
		if l, ok := p.Get("license").(string); ok {
			r = append(r, l)
		} else if f, ok := p.Get("license-file").(string); ok {
			r = append(r, "LicenseRef-fichier:"+f)
		}
		return true
	})
	return propres(r)
}

// metadonneesPy lit License-Expression, sinon License (première ligne), d'un METADATA ou PKG-INFO.
func metadonneesPy(t []byte) []string {
	r := textproto.NewReader(bufio.NewReader(bytes.NewReader(t)))
	h, _ := r.ReadMIMEHeader()
	if e := h.Get("License-Expression"); e != "" {
		return []string{e}
	}
	if l := strings.TrimSpace(strings.SplitN(h.Get("License"), "\n", 2)[0]); l != "" && l != "UNKNOWN" && len(l) < 200 {
		return []string{l}
	}
	var r2 []string
	for _, c := range h.Values("Classifier") {
		if strings.HasPrefix(c, "License :: ") {
			p := strings.Split(c, " :: ")
			r2 = append(r2, p[len(p)-1])
		}
	}
	return r2
}

func wheel(b []byte) []string {
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return nil
	}
	for _, f := range z.File {
		if strings.Count(f.Name, "/") == 1 && strings.HasSuffix(f.Name, ".dist-info/METADATA") && f.UncompressedSize64 < maxMeta {
			rc, err := f.Open()
			if err != nil {
				return nil
			}
			c, _ := io.ReadAll(rc)
			rc.Close()
			return propres(metadonneesPy(c))
		}
	}
	return nil
}

func sdist(chemin string, b []byte) []string {
	var r []string
	if strings.HasSuffix(chemin, ".zip") {
		z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
		if err != nil {
			return nil
		}
		for _, f := range z.File {
			if strings.Count(f.Name, "/") == 1 && strings.HasSuffix(f.Name, "/PKG-INFO") {
				rc, err := f.Open()
				if err != nil {
					return nil
				}
				c, _ := io.ReadAll(io.LimitReader(rc, maxMeta))
				rc.Close()
				return propres(metadonneesPy(c))
			}
		}
		return nil
	}
	membresTar(b, true, func(nom string, lire func() []byte) bool {
		if strings.Count(nom, "/") == 1 && strings.HasSuffix(nom, "/PKG-INFO") {
			r = metadonneesPy(lire())
			return true
		}
		return false
	})
	return propres(r)
}

// gem : metadata.gz est un YAML de Ruby (étiquettes !ruby/object) ; seule la liste « licenses: » est lue, ligne
// à ligne, sans évaluer le reste.
func gem(b []byte) []string {
	var r []string
	membresTar(b, false, func(nom string, lire func() []byte) bool {
		if nom != "metadata.gz" {
			return false
		}
		z, err := gzip.NewReader(bytes.NewReader(lire()))
		if err != nil {
			return true
		}
		t, _ := io.ReadAll(io.LimitReader(z, maxMeta))
		dans := false
		for _, l := range strings.Split(string(t), "\n") {
			switch {
			case strings.HasPrefix(l, "licenses:"):
				reste := strings.TrimSpace(strings.TrimPrefix(l, "licenses:"))
				if strings.HasPrefix(reste, "[") {
					for _, x := range strings.Split(strings.Trim(reste, "[]"), ",") {
						if x = strings.Trim(strings.TrimSpace(x), `"'`); x != "" {
							r = append(r, x)
						}
					}
					return true
				}
				dans = true
			case dans && strings.HasPrefix(l, "- "):
				r = append(r, strings.Trim(strings.TrimSpace(l[2:]), `"'`))
			case dans:
				return true
			}
		}
		return true
	})
	return propres(r)
}

func pom(b []byte) []string {
	if bytes.Contains(b, []byte("<!DOCTYPE")) || bytes.Contains(b, []byte("<!ENTITY")) {
		return nil
	}
	x, err := xmlarbre.Lire(b)
	if err != nil {
		return nil
	}
	var r []string
	for _, ls := range x.Enfants {
		if ls.Nom != "licenses" {
			continue
		}
		for _, l := range ls.Enfants {
			for _, n := range l.Enfants {
				if n.Nom == "name" && strings.TrimSpace(n.Texte) != "" {
					r = append(r, strings.TrimSpace(n.Texte))
				}
			}
		}
	}
	return propres(r)
}

func nupkg(b []byte) []string {
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return nil
	}
	for _, f := range z.File {
		if strings.Contains(f.Name, "/") || !strings.HasSuffix(strings.ToLower(f.Name), ".nuspec") || f.UncompressedSize64 > maxMeta {
			continue
		}
		rc, err := f.Open()
		if err != nil {
			return nil
		}
		c, _ := io.ReadAll(rc)
		rc.Close()
		if bytes.Contains(c, []byte("<!DOCTYPE")) {
			return nil
		}
		x, err := xmlarbre.Lire(c)
		if err != nil {
			return nil
		}
		for _, m := range x.Enfants {
			if m.Nom != "metadata" {
				continue
			}
			for _, l := range m.Enfants {
				if l.Nom == "license" {
					if t, _ := l.Attr("type"); t == "expression" {
						return propres([]string{strings.TrimSpace(l.Texte)})
					}
					return propres([]string{"LicenseRef-fichier:" + strings.TrimSpace(l.Texte)})
				}
			}
			for _, l := range m.Enfants {
				if l.Nom == "licenseUrl" && strings.TrimSpace(l.Texte) != "" {
					return []string{"LicenseRef-adresse:" + strings.TrimSpace(l.Texte)}
				}
			}
		}
	}
	return nil
}

// rpm : étiquette LICENSE (1014) de l'en-tête principal, après le lead (96 octets) et l'en-tête de signature.
func rpm(b []byte) []string {
	if len(b) < 96 || !bytes.Equal(b[:4], []byte{0xed, 0xab, 0xee, 0xdb}) {
		return nil
	}
	lireEntete := func(off int) (map[uint32][]byte, int, bool) {
		if off+16 > len(b) || !bytes.Equal(b[off:off+3], []byte{0x8e, 0xad, 0xe8}) {
			return nil, 0, false
		}
		n, taille := int(binary.BigEndian.Uint32(b[off+8:])), int(binary.BigEndian.Uint32(b[off+12:]))
		debut := off + 16 + 16*n
		if n > 100000 || debut+taille > len(b) {
			return nil, 0, false
		}
		r := map[uint32][]byte{}
		for i := 0; i < n; i++ {
			e := b[off+16+16*i:]
			tag, genre, o := binary.BigEndian.Uint32(e), binary.BigEndian.Uint32(e[4:]), int(binary.BigEndian.Uint32(e[8:]))
			if genre == 6 && o < taille {
				s := b[debut+o : debut+taille]
				if z := bytes.IndexByte(s, 0); z >= 0 {
					r[tag] = s[:z]
				}
			}
		}
		return r, debut + taille, true
	}
	_, fin, ok := lireEntete(96)
	if !ok {
		return nil
	}
	if r := fin % 8; r != 0 {
		fin += 8 - r
	}
	h, _, ok := lireEntete(fin)
	if !ok {
		return nil
	}
	if l, ok := h[1014]; ok && len(l) > 0 {
		return []string{string(l)}
	}
	return nil
}

func propres(l []string) []string {
	var r []string
	for _, x := range l {
		x = strings.TrimSpace(x)
		if x != "" && !commun.A(r, x) {
			r = append(r, x)
		}
	}
	return r
}
