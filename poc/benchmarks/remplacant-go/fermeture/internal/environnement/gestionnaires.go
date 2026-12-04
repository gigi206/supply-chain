package environnement

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"encoding/xml"
	"io"
	"os"
	"path"
	"path/filepath"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/empreinte"
	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/valeur"
)

// vendorCargo déballe chaque .crate contrôlé dans <travail>/cargo/vendor/<nom>-<version>/ avec son
// .cargo-checksum.json, et écrit la configuration qui remplace crates.io par ce dossier (hors réseau).
func vendorCargo(sortie, travail string, fs []Fichier, e *Environnement) error {
	vendor := filepath.Join(travail, "cargo", "vendor")
	for _, f := range fs {
		if !strings.HasPrefix(f.Chemin, "cargo/") || !strings.HasSuffix(f.Chemin, ".crate") {
			continue
		}
		b, err := recontroler(sortie, f)
		if err != nil {
			return err
		}
		base := strings.TrimSuffix(path.Base(f.Chemin), ".crate")
		if err := deballerCrate(b, base, filepath.Join(vendor, base), f.SHA256); err != nil {
			return err
		}
	}
	home := filepath.Join(travail, "cargo", "home")
	if err := os.MkdirAll(home, 0o755); err != nil {
		return err
	}
	cfg := "[source.crates-io]\nreplace-with = \"fermeture\"\n\n[source.fermeture]\ndirectory = " + tomlChaine(vendor) + "\n\n[net]\noffline = true\n"
	if err := os.WriteFile(filepath.Join(home, "config.toml"), []byte(cfg), 0o644); err != nil {
		return err
	}
	e.poser("CARGO_HOME", home)
	e.poser("CARGO_NET_OFFLINE", "true")
	e.Ecrits = append(e.Ecrits, vendor, filepath.Join(home, "config.toml"))
	e.NonCouverts = append(e.NonCouverts, "cargo : dépendances git non servies par le dossier vendor (seules les crates du registre le sont)")
	return nil
}

func tomlChaine(s string) string {
	return `"` + strings.NewReplacer(`\`, `\\`, `"`, `\"`).Replace(s) + `"`
}

// deballerCrate écrit les fichiers ordinaires d'un .crate (tous sous « <base>/ », sans « .. ») et la somme de chacun.
func deballerCrate(b []byte, base, dest, sha string) error {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return commun.Refuser("%s.crate : %v", base, err)
	}
	t := tar.NewReader(z)
	sommes := valeur.NouvelObjet()
	for {
		h, err := t.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			return commun.Refuser("%s.crate : %v", base, err)
		}
		if h.Typeflag == tar.TypeDir {
			continue
		}
		rel, ok := strings.CutPrefix(h.Name, base+"/")
		if !ok || rel == "" || commun.A(strings.Split(rel, "/"), "..") || strings.HasPrefix(rel, "/") {
			return commun.Refuser("%s.crate : membre hors de %s/ : %s", base, base, commun.ReprChaine(h.Name))
		}
		if h.Typeflag != tar.TypeReg {
			continue // lien ou autre : non servi, comme cargo vendor qui ne garde que les fichiers
		}
		c, err := io.ReadAll(t)
		if err != nil {
			return commun.Refuser("%s.crate : %v", base, err)
		}
		p := filepath.Join(dest, filepath.FromSlash(rel))
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(p, c, 0o644); err != nil {
			return err
		}
		sommes.Poser(rel, empreinte.SHA256(c))
	}
	o := valeur.NouvelObjet()
	o.Ajouter("files", sommes)
	o.Ajouter("package", sha)
	return os.WriteFile(filepath.Join(dest, ".cargo-checksum.json"), jsonstrict.Ecrire(o, jsonstrict.Options{TrierCle: true}), 0o644)
}

// mavenSettings écrit un settings.xml : miroir unique vers deps/maven, dépôt local neuf ; les sommes de confiance de
// la fermeture (maven-sommes) sont données à Maven par MAVEN_ARGS.
func mavenSettings(sortie, travail string, e *Environnement) error {
	d := filepath.Join(travail, "maven")
	if err := os.MkdirAll(d, 0o755); err != nil {
		return err
	}
	esc := func(s string) string {
		var b bytes.Buffer
		_ = xml.EscapeText(&b, []byte(s))
		return b.String()
	}
	s := `<?xml version="1.0" encoding="UTF-8"?>
<settings xmlns="http://maven.apache.org/SETTINGS/1.2.0">
  <localRepository>` + esc(filepath.Join(d, "depot")) + `</localRepository>
  <mirrors>
    <mirror>
      <id>fermeture</id>
      <mirrorOf>*</mirrorOf>
      <url>file://` + esc(commun.Quote(filepath.Join(sortie, "deps", "maven"), "/")) + `</url>
    </mirror>
  </mirrors>
</settings>
`
	p := filepath.Join(d, "settings.xml")
	if err := os.WriteFile(p, []byte(s), 0o644); err != nil {
		return err
	}
	args := "-s " + p
	if commun.EstFichier(filepath.Join(sortie, "maven-sommes", "checksums.sha256")) {
		// propriétés de Maven Resolver mesurées par le banc hors_reseau_images.py (l. 194 à 196) : « Loaded 1008 trusted
		// checksums », puis refus d'un jar changé (resultats/img-7-java.log)
		args += " -Daether.artifactResolver.postProcessor.trustedChecksums=true" +
			" -Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256" +
			" -Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true" +
			" -Daether.trustedChecksumsSource.summaryFile=true" +
			" -Daether.trustedChecksumsSource.summaryFile.basedir=" + filepath.Join(sortie, "maven-sommes") +
			" -Daether.trustedChecksumsSource.summaryFile.originAware=false"
	}
	e.poser("MAVEN_ARGS", args)
	e.Ecrits = append(e.Ecrits, p)
	return nil
}

// nugetConfig écrit un nuget.config dont la seule source est deps/nuget (forme <id>/<version>/<id>.<version>.nupkg).
func nugetConfig(deps, travail string, e *Environnement) error {
	d := filepath.Join(travail, "nuget")
	if err := os.MkdirAll(d, 0o755); err != nil {
		return err
	}
	var b bytes.Buffer
	_ = xml.EscapeText(&b, []byte(filepath.Join(deps, "nuget")))
	s := `<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
    <add key="fermeture" value="` + b.String() + `" />
  </packageSources>
</configuration>
`
	p := filepath.Join(d, "nuget.config")
	if err := os.WriteFile(p, []byte(s), 0o644); err != nil {
		return err
	}
	e.poser("NUGET_PACKAGES", filepath.Join(d, "paquets"))
	e.poser("FERMETURE_NUGET_CONFIG", p)
	e.Ecrits = append(e.Ecrits, p)
	return nil
}
