// Package depotgit écrit et relit le dépôt nu superficiel d'un commit, tel que l'écrit fermer.py : objets libres en
// deflate « stocké », tar USTAR trié, dates et propriétaires à 0, égal octet pour octet à celui de l'oracle.
package depotgit

import (
	"archive/tar"
	"bytes"
	"compress/zlib"
	"crypto/sha1"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"hash/adler32"
	"io"
	"regexp"
	"sort"
	"strconv"
	"strings"

	"fermeture/internal/commun"
)

// Objet git : type (commit, tree, blob, tag) et contenu.
type Objet struct {
	Genre   string
	Contenu []byte
}

// NomObjet renvoie le sha1 de « type taille\0contenu ».
func NomObjet(genre string, c []byte) string {
	h := sha1.New()
	fmt.Fprintf(h, "%s %d\x00", genre, len(c))
	h.Write(c)
	return hex.EncodeToString(h.Sum(nil))
}

var reArbre = regexp.MustCompile(`^tree ([0-9a-f]{40})\n`)

// Lanceur lance git et renvoie sa sortie standard (erreur si le code de sortie n'est pas nul).
type Lanceur func(entree []byte, args ...string) ([]byte, error)

// Objets suit objets_git : objets atteints depuis le commit, chaque nom recalculé, la fermeture (commit, arbres,
// blobs) parcourue par l'outil sans croire rev-list. Renvoie aussi le nombre de sous-modules (liens 160000).
func Objets(git Lanceur, commit string) (map[string]Objet, int, error) {
	l, err := git(nil, "rev-list", "--objects", "--no-walk", commit)
	if err != nil {
		return nil, 0, err
	}
	var noms []string
	for _, x := range strings.Split(strings.ToValidUTF8(string(l), "�"), "\n") {
		if strings.TrimSpace(x) != "" {
			noms = append(noms, strings.Fields(x)[0])
		}
	}
	var entree bytes.Buffer
	for _, n := range noms {
		entree.WriteString(n + "\n")
	}
	s, err := git(entree.Bytes(), "cat-file", "--batch")
	if err != nil {
		return nil, 0, err
	}
	lu := map[string]Objet{}
	for i := 0; i < len(s); {
		j := bytes.IndexByte(s[i:], '\n')
		if j < 0 {
			return nil, 0, commun.Refuser("git : sortie de cat-file tronquée")
		}
		t := strings.Fields(string(s[i : i+j]))
		if len(t) != 3 {
			n := "?"
			if len(t) > 0 {
				n = premier(t[0], 12)
			}
			return nil, 0, commun.Refuser("git : objet absent %s", n)
		}
		taille, err := strconv.Atoi(t[2])
		if err != nil || i+j+1+taille > len(s) {
			return nil, 0, commun.Refuser("git : objet absent %s", premier(t[0], 12))
		}
		c := s[i+j+1 : i+j+1+taille]
		i += j + 2 + taille
		if NomObjet(t[1], c) != t[0] {
			return nil, 0, commun.Refuser("git : objet %s ne suit pas son nom", premier(t[0], 12))
		}
		lu[t[0]] = Objet{t[1], c}
	}
	if lu[commit].Genre != "commit" {
		return nil, 0, commun.Refuser("git : commit absent")
	}
	m := reArbre.FindSubmatch(lu[commit].Contenu)
	if m == nil {
		return nil, 0, commun.Refuser("git : commit illisible")
	}
	pile, vus, liens := []string{string(m[1])}, map[string]bool{commit: true}, 0
	for len(pile) > 0 {
		a := pile[len(pile)-1]
		pile = pile[:len(pile)-1]
		if vus[a] {
			continue
		}
		if lu[a].Genre != "tree" {
			return nil, 0, commun.Refuser("git : arbre absent %s", premier(a, 12))
		}
		vus[a] = true
		x := lu[a].Contenu
		for k := 0; k < len(x); {
			sp, nul := bytes.IndexByte(x[k:], ' '), bytes.IndexByte(x[k:], 0)
			if sp < 0 || nul < 0 || k+nul+21 > len(x) {
				return nil, 0, commun.Refuser("git : arbre illisible %s", premier(a, 12))
			}
			mode, nom := string(x[k:k+sp]), hex.EncodeToString(x[k+nul+1:k+nul+21])
			k += nul + 21
			switch {
			case mode == "160000":
				liens++
			case mode == "40000":
				pile = append(pile, nom)
			case lu[nom].Genre == "blob":
				vus[nom] = true
			default:
				return nil, 0, commun.Refuser("git : blob absent %s", premier(nom, 12))
			}
		}
	}
	r := map[string]Objet{}
	for n := range vus {
		r[n] = lu[n]
	}
	return r, liens, nil
}

func premier(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n]
}

// DeflateStocke suit deflate_stocke : zlib sans compression, le même octet pour octet partout.
func DeflateStocke(x []byte) []byte {
	r := []byte{0x78, 0x01}
	var blocs [][]byte
	for i := 0; i < len(x); i += 0xFFFF {
		f := i + 0xFFFF
		if f > len(x) {
			f = len(x)
		}
		blocs = append(blocs, x[i:f])
	}
	if len(blocs) == 0 {
		blocs = [][]byte{{}}
	}
	for k, b := range blocs {
		fin := byte(0)
		if k == len(blocs)-1 {
			fin = 1
		}
		r = append(r, fin)
		r = binary.LittleEndian.AppendUint16(r, uint16(len(b)))
		r = binary.LittleEndian.AppendUint16(r, uint16(len(b))^0xFFFF)
		r = append(r, b...)
	}
	return binary.BigEndian.AppendUint32(r, adler32.Checksum(x))
}

// ConfigDepot est la configuration du dépôt nu écrit.
const ConfigDepot = "[core]\n\trepositoryformatversion = 0\n\tbare = true\n"

// Tar suit depot_tar : dépôt nu superficiel, HEAD détaché sur le commit, aucune référence ni configuration du poste.
func Tar(objets map[string]Objet, commit string) []byte {
	f := map[string][]byte{"HEAD": []byte(commit + "\n"), "config": []byte(ConfigDepot), "shallow": []byte(commit + "\n")}
	dossiers := map[string]bool{"objects": true, "refs": true, "refs/heads": true, "refs/tags": true}
	for n, o := range objets {
		f["objects/"+n[:2]+"/"+n[2:]] = DeflateStocke(append([]byte(fmt.Sprintf("%s %d\x00", o.Genre, len(o.Contenu))), o.Contenu...))
		dossiers["objects/"+n[:2]] = true
	}
	var noms []string
	for n := range dossiers {
		noms = append(noms, n)
	}
	for n := range f {
		noms = append(noms, n)
	}
	sort.Strings(noms)
	var b bytes.Buffer
	for _, n := range noms {
		if dossiers[n] {
			b.Write(entete(n+"/", 0o755, 0, '5'))
			continue
		}
		b.Write(entete(n, 0o644, len(f[n]), '0'))
		b.Write(f[n])
		if r := len(f[n]) % 512; r > 0 {
			b.Write(make([]byte, 512-r))
		}
	}
	b.Write(make([]byte, 1024))
	if r := b.Len() % 10240; r > 0 {
		b.Write(make([]byte, 10240-r))
	}
	return b.Bytes()
}

// entete écrit un en-tête USTAR comme TarInfo.tobuf(USTAR_FORMAT) de Python 3.13 (uid, gid et dates à 0, noms vides).
func entete(nom string, mode, taille int, genre byte) []byte {
	h := make([]byte, 512)
	octal := func(off, n int, v int) {
		s := fmt.Sprintf("%0*o", n-1, v)
		copy(h[off:], s)
		h[off+n-1] = 0
	}
	copy(h[0:100], nom)
	octal(100, 8, mode)
	octal(108, 8, 0)
	octal(116, 8, 0)
	octal(124, 12, taille)
	octal(136, 12, 0)
	copy(h[148:156], "        ")
	h[156] = genre
	copy(h[257:265], "ustar\x0000")
	// devmajor et devminor restent vides (NUL) hors périphériques, comme tarfile de Python 3.13
	somme := 0
	for _, c := range h {
		somme += int(c)
	}
	copy(h[148:], fmt.Sprintf("%06o\x00", somme))
	return h
}

var (
	reMembreObjet = regexp.MustCompile(`^objects/[0-9a-f]{2}/[0-9a-f]{38}$|^HEAD$|^config$|^shallow$`)
	reDossierObj  = regexp.MustCompile(`^objects/[0-9a-f]{2}$`)
)

// LireTar suit lire_depot_tar : objets d'un .git.tar de l'outil, chaque nom recalculé, tout membre non prévu refusé.
func LireTar(b []byte) (map[string]Objet, error) {
	r := map[string]Objet{}
	t := tar.NewReader(bytes.NewReader(b))
	for {
		h, err := t.Next()
		if err == io.EOF {
			return r, nil
		}
		if err != nil {
			return nil, commun.Refuser(".git.tar illisible : %v", err)
		}
		nom := h.Name
		if h.Typeflag == tar.TypeDir {
			nom = strings.TrimRight(nom, "/")
			if nom == "objects" || nom == "refs" || nom == "refs/heads" || nom == "refs/tags" || reDossierObj.MatchString(nom) {
				continue
			}
		}
		if (h.Typeflag != tar.TypeReg && h.Typeflag != tar.TypeRegA) || !reMembreObjet.MatchString(nom) {
			return nil, commun.Refuser(".git.tar : membre non prévu '%s'", nom)
		}
		if !strings.HasPrefix(nom, "objects/") {
			continue
		}
		z, err := zlib.NewReader(t)
		if err != nil {
			return nil, commun.Refuser(".git.tar : objet illisible %s", nom)
		}
		x, err := io.ReadAll(z)
		if err != nil {
			return nil, commun.Refuser(".git.tar : objet illisible %s", nom)
		}
		tete, c, ok := bytes.Cut(x, []byte{0})
		mots := strings.Fields(string(tete))
		n := nom[8:10] + nom[11:]
		if !ok || len(mots) != 2 {
			return nil, commun.Refuser(".git.tar : objet %s ne suit pas son nom", n[:12])
		}
		taille, err := strconv.Atoi(mots[1])
		s := sha1.Sum(x)
		if err != nil || taille != len(c) || hex.EncodeToString(s[:]) != n {
			return nil, commun.Refuser(".git.tar : objet %s ne suit pas son nom", n[:12])
		}
		r[n] = Objet{mots[0], c}
	}
}

// ErrAbsent : objet manquant (usage interne).
var ErrAbsent = errors.New("absent")
