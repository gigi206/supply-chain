// Package empreinte calcule et vérifie les empreintes des fichiers reçus : algorithmes de hachage, dirhash « h1 »
// de Go, paquet NuGet sans sa signature de dépôt. Port des fonctions du même rôle de fermer.py.
package empreinte

import (
	"archive/zip"
	"bytes"
	"crypto/md5"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/sha3"
	"crypto/sha512"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"hash"
	"io"
	"sort"
	"strings"

	"fermeture/internal/commun"
)

// Fortes : un fichier n'est admis que si une au moins de ces empreintes est vérifiée.
var Fortes = map[string]bool{"sha224": true, "sha256": true, "sha384": true, "sha512": true, "sha3_224": true, "sha3_256": true,
	"sha3_384": true, "sha3_512": true, "h1": true}

// Nouveau renvoie le hachage de l'algorithme (noms de hashlib).
func Nouveau(alg string) (hash.Hash, error) {
	switch alg {
	case "md5":
		return md5.New(), nil
	case "sha1":
		return sha1.New(), nil
	case "sha224":
		return sha256.New224(), nil
	case "sha256":
		return sha256.New(), nil
	case "sha384":
		return sha512.New384(), nil
	case "sha512":
		return sha512.New(), nil
	case "sha3_224":
		return sha3.New224(), nil
	case "sha3_256":
		return sha3.New256(), nil
	case "sha3_384":
		return sha3.New384(), nil
	case "sha3_512":
		return sha3.New512(), nil
	}
	return nil, commun.Refuser("algorithme non prévu : %s", alg)
}

// Hex renvoie l'empreinte hexadécimale de b.
func Hex(alg string, b []byte) (string, error) {
	h, err := Nouveau(alg)
	if err != nil {
		return "", err
	}
	h.Write(b)
	return hex.EncodeToString(h.Sum(nil)), nil
}

// SHA256 renvoie le sha256 hexadécimal de b.
func SHA256(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

// H1Zip suit h1_zip : dirhash « h1 » d'une archive de module Go.
func H1Zip(b []byte) (string, error) {
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return "", commun.Refuser("File is not a zip file")
	}
	var noms []string
	vus := map[string]*zip.File{}
	for _, f := range z.File {
		if strings.HasSuffix(f.Name, "/") {
			continue
		}
		if _, ok := vus[f.Name]; ok {
			return "", commun.Refuser("archive Go à noms en double")
		}
		vus[f.Name] = f
		noms = append(noms, f.Name)
	}
	sort.Strings(noms)
	s := sha256.New()
	for _, n := range noms {
		r, err := vus[n].Open()
		if err != nil {
			return "", commun.Refuser("archive Go illisible : %v", err)
		}
		c, err := io.ReadAll(r)
		r.Close()
		if err != nil {
			return "", commun.Refuser("archive Go illisible : %v", err)
		}
		fmt.Fprintf(s, "%s  %s\n", SHA256(c), n)
	}
	return base64.StdEncoding.EncodeToString(s.Sum(nil)), nil
}

// H1Mod suit h1_mod : dirhash d'un go.mod seul.
func H1Mod(b []byte) string {
	s := sha256.Sum256([]byte(SHA256(b) + "  go.mod\n"))
	return base64.StdEncoding.EncodeToString(s[:])
}

// Verifier suit verifier : toutes les empreintes données doivent être justes, une au moins forte. Renvoie les noms
// vérifiés, dans l'ordre des empreintes.
func Verifier(b []byte, hs commun.Empreintes) ([]string, error) {
	var ok []string
	fort := false
	for _, x := range hs {
		var calc string
		var err error
		if x.Alg == "h1" {
			calc, err = H1Zip(b)
		} else {
			calc, err = Hex(x.Alg, b)
		}
		if err != nil {
			return nil, err
		}
		if calc != x.Hex {
			return nil, commun.Refuser("empreinte %s fausse : attendu %s…, reçu %s…", x.Alg, prefixe(x.Hex, 24), prefixe(calc, 24))
		}
		ok = append(ok, x.Alg)
		fort = fort || Fortes[x.Alg]
	}
	if !fort {
		l := "aucune"
		if len(ok) > 0 {
			l = "['" + strings.Join(ok, "', '") + "']"
		}
		return nil, commun.Refuser("aucune empreinte forte vérifiée (%s)", l)
	}
	return ok, nil
}

func prefixe(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n]
}

// VerifierParmi suit verifier_parmi (Gradle) : pour chaque algorithme, la valeur calculée doit être l'une des admises.
func VerifierParmi(b []byte, valeurs map[string][]string) (map[string]string, error) {
	algs := make([]string, 0, len(valeurs))
	for a := range valeurs {
		algs = append(algs, a)
	}
	sort.Strings(algs)
	ok := map[string]string{}
	fort := false
	for _, a := range algs {
		calc, err := Hex(a, b)
		if err != nil {
			return nil, err
		}
		if !commun.A(valeurs[a], calc) {
			return nil, commun.Refuser("empreinte %s fausse : reçu %s…, aucune des %d admises", a, prefixe(calc, 24), len(valeurs[a]))
		}
		ok[a] = calc
		fort = fort || Fortes[a]
	}
	if !fort {
		return nil, commun.Refuser("aucune empreinte forte vérifiée")
	}
	return ok, nil
}

// NugetSansSignature suit nuget_sans_signature : le .nupkg sans son entrée .signature.p7s (la dernière), en-têtes
// recalés ; c'est ce que mesure contentHash. Sans signature : inchangé.
func NugetSansSignature(b []byte) ([]byte, error) {
	e := bytes.LastIndex(b, []byte("PK\x05\x06"))
	if e < 0 || len(b)-e < 22 {
		return nil, commun.Refuser("nupkg : fin de répertoire absente")
	}
	le := binary.LittleEndian
	disque, disqueCD, nIci, n := le.Uint16(b[e+4:]), le.Uint16(b[e+6:]), le.Uint16(b[e+8:]), le.Uint16(b[e+10:])
	tailleCD, debutCD, lcom := le.Uint32(b[e+12:]), le.Uint32(b[e+16:]), le.Uint16(b[e+20:])
	if n == 0xFFFF || debutCD == 0xFFFFFFFF || disque != 0 || disqueCD != 0 || nIci != n || int(debutCD)+int(tailleCD) != e {
		return nil, commun.Refuser("nupkg : forme non prévue (zip64, multidisque ou répertoire décalé)")
	}
	type rec struct {
		i, l int
		nom  string
		off  int
	}
	var recs []rec
	i := int(debutCD)
	for k := 0; k < int(n); k++ {
		if i+46 > len(b) || string(b[i:i+4]) != "PK\x01\x02" {
			return nil, commun.Refuser("nupkg : répertoire illisible")
		}
		ln, lx, lc := int(le.Uint16(b[i+28:])), int(le.Uint16(b[i+30:])), int(le.Uint16(b[i+32:]))
		if i+46+ln > len(b) {
			return nil, commun.Refuser("nupkg : zip tronqué")
		}
		recs = append(recs, rec{i, 46 + ln + lx + lc, string(b[i+46 : i+46+ln]), int(le.Uint32(b[i+42:]))})
		i += 46 + ln + lx + lc
	}
	var sig []rec
	for _, r := range recs {
		if r.nom == ".signature.p7s" {
			sig = append(sig, r)
		}
	}
	if len(sig) == 0 {
		return b, nil
	}
	if len(sig) > 1 {
		return nil, commun.Refuser("nupkg : deux signatures")
	}
	lr, off := sig[0].l, sig[0].off
	if off+30 > len(b) || string(b[off:off+4]) != "PK\x03\x04" {
		return nil, commun.Refuser("nupkg : en-tête local de la signature illisible")
	}
	tailleC := int(le.Uint32(b[off+18:]))
	ln, lx := int(le.Uint16(b[off+26:])), int(le.Uint16(b[off+28:]))
	if off+30+ln+lx+tailleC != int(debutCD) {
		return nil, commun.Refuser("nupkg : la signature n'est pas la dernière entrée")
	}
	lg := int(debutCD) - off
	r := append([]byte(nil), b[:off]...)
	for _, x := range recs {
		if x.nom == ".signature.p7s" {
			continue
		}
		if x.off > off {
			return nil, commun.Refuser("nupkg : entrée après la signature")
		}
		r = append(r, b[x.i:x.i+x.l]...)
	}
	fin := make([]byte, 22)
	le.PutUint32(fin[0:], 0x06054b50)
	le.PutUint16(fin[8:], n-1)
	le.PutUint16(fin[10:], n-1)
	le.PutUint32(fin[12:], tailleCD-uint32(lr))
	le.PutUint32(fin[16:], debutCD-uint32(lg))
	le.PutUint16(fin[20:], lcom)
	r = append(r, fin...)
	return append(r, b[e+22:]...), nil
}
