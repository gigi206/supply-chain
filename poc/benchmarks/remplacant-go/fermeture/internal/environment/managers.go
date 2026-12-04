package environment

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

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/format/jsonstrict"
	"closure/internal/value"
)

// cargoVendor unpacks each checked .crate into <work>/cargo/vendor/<name>-<version>/ with its
// .cargo-checksum.json, and writes the configuration that replaces crates.io with this directory (offline).
func cargoVendor(output, work string, fs []File, e *Environment) error {
	vendor := filepath.Join(work, "cargo", "vendor")
	for _, f := range fs {
		if !strings.HasPrefix(f.Path, "cargo/") || !strings.HasSuffix(f.Path, ".crate") {
			continue
		}
		b, err := recheck(output, f)
		if err != nil {
			return err
		}
		base := strings.TrimSuffix(path.Base(f.Path), ".crate")
		if err := unpackCrate(b, base, filepath.Join(vendor, base), f.SHA256); err != nil {
			return err
		}
	}
	home := filepath.Join(work, "cargo", "home")
	if err := os.MkdirAll(home, 0o755); err != nil {
		return err
	}
	gitDeps := false
	for _, f := range fs {
		gitDeps = gitDeps || strings.HasPrefix(f.Path, "git/")
	}
	cfg := "[source.crates-io]\nreplace-with = \"closure\"\n\n[source.closure]\ndirectory = " + tomlString(vendor) + "\n"
	if gitDeps {
		cfg += "\n[net]\ngit-fetch-with-cli = true\n"
	} else {
		cfg += "\n[net]\noffline = true\n"
	}
	if err := os.WriteFile(filepath.Join(home, "config.toml"), []byte(cfg), 0o644); err != nil {
		return err
	}
	e.place("CARGO_HOME", home)
	if gitDeps {
		// git dependencies: cargo fetches them with the git command, which the git configuration of the environment
		// (GIT_CONFIG_GLOBAL, insteadOf) sends to the closure's bare repositories; offline mode would forbid that fetch.
		// The registry is the vendor directory: nothing else is reachable without network.
		e.place("CARGO_NET_GIT_FETCH_WITH_CLI", "true")
	} else {
		e.place("CARGO_NET_OFFLINE", "true")
	}
	e.Written = append(e.Written, vendor, filepath.Join(home, "config.toml"))
	return nil
}

func tomlString(s string) string {
	return `"` + strings.NewReplacer(`\`, `\\`, `"`, `\"`).Replace(s) + `"`
}

// unpackCrate writes the regular files of a .crate (all under "<base>/", without "..") and the checksum of each.
func unpackCrate(b []byte, base, dest, sha string) error {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return common.Refuse("%s.crate: %v", base, err)
	}
	t := tar.NewReader(z)
	checksums := value.NewObject()
	for {
		h, err := t.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			return common.Refuse("%s.crate: %v", base, err)
		}
		if h.Typeflag == tar.TypeDir {
			continue
		}
		rel, ok := strings.CutPrefix(h.Name, base+"/")
		if !ok || rel == "" || common.A(strings.Split(rel, "/"), "..") || strings.HasPrefix(rel, "/") {
			return common.Refuse("%s.crate: member outside %s/: %s", base, base, common.ReprStr(h.Name))
		}
		if h.Typeflag != tar.TypeReg {
			continue // link or other: not served, like cargo vendor which keeps only files
		}
		c, err := io.ReadAll(t)
		if err != nil {
			return common.Refuse("%s.crate: %v", base, err)
		}
		p := filepath.Join(dest, filepath.FromSlash(rel))
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(p, c, 0o644); err != nil {
			return err
		}
		checksums.Set(rel, digest.SHA256(c))
	}
	o := value.NewObject()
	o.Add("files", checksums)
	o.Add("package", sha)
	return os.WriteFile(filepath.Join(dest, ".cargo-checksum.json"), jsonstrict.Marshal(o, jsonstrict.Options{SortKeys: true}), 0o644)
}

// mavenSettings writes a settings.xml: a single mirror to deps/maven, a fresh local repository; the trusted checksums of
// the closure (maven-checksums) are given to Maven through MAVEN_ARGS.
func mavenSettings(output, work string, e *Environment) error {
	d := filepath.Join(work, "maven")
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
  <localRepository>` + esc(filepath.Join(d, "repository")) + `</localRepository>
  <mirrors>
    <mirror>
      <id>closure</id>
      <mirrorOf>*</mirrorOf>
      <url>file://` + esc(common.Quote(filepath.Join(output, "deps", "maven"), "/")) + `</url>
    </mirror>
  </mirrors>
</settings>
`
	p := filepath.Join(d, "settings.xml")
	if err := os.WriteFile(p, []byte(s), 0o644); err != nil {
		return err
	}
	args := "-s " + p
	if common.IsRegularFile(filepath.Join(output, "maven-checksums", "checksums.sha256")) {
		// Maven Resolver properties measured by the bench hors_reseau_images.py (l. 194 to 196): "Loaded 1008 trusted
		// checksums", then refusal of a modified jar (resultats/img-7-java.log)
		args += " -Daether.artifactResolver.postProcessor.trustedChecksums=true" +
			" -Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256" +
			" -Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true" +
			" -Daether.trustedChecksumsSource.summaryFile=true" +
			" -Daether.trustedChecksumsSource.summaryFile.basedir=" + filepath.Join(output, "maven-checksums") +
			" -Daether.trustedChecksumsSource.summaryFile.originAware=false"
	}
	e.place("MAVEN_ARGS", args)
	e.Written = append(e.Written, p)
	return nil
}

// nugetConfig writes a nuget.config whose only source is deps/nuget (form <id>/<version>/<id>.<version>.nupkg).
func nugetConfig(deps, work string, e *Environment) error {
	d := filepath.Join(work, "nuget")
	if err := os.MkdirAll(d, 0o755); err != nil {
		return err
	}
	var b bytes.Buffer
	_ = xml.EscapeText(&b, []byte(filepath.Join(deps, "nuget")))
	s := `<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
    <add key="closure" value="` + b.String() + `" />
  </packageSources>
</configuration>
`
	p := filepath.Join(d, "nuget.config")
	if err := os.WriteFile(p, []byte(s), 0o644); err != nil {
		return err
	}
	e.place("NUGET_PACKAGES", filepath.Join(d, "packages"))
	e.place("CLOSURE_NUGET_CONFIG", p)
	e.Written = append(e.Written, p)
	return nil
}
