package environment

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

// mesonCache serves deps/meson as meson's package cache: meson takes a wrap's source and patch archives from
// MESON_PACKAGE_CACHE_DIR when the file name matches, and checks each against the wrap's source_hash and patch_hash.
func mesonCache(output string, e *Environment) {
	e.place("MESON_PACKAGE_CACHE_DIR", filepath.Join(output, "deps", "meson"))
}

// cmakeArgument quotes s as a CMake bracket argument, whose content is taken literally (no escapes, no variables).
func cmakeArgument(s string) string {
	eq := ""
	for strings.Contains(s, "]"+eq+"]") {
		eq += "="
	}
	return "[" + eq + "[" + s + "]" + eq + "]"
}

// cmakeDeclarations writes a CMake file declaring, for each archive under deps/cmake/<name>/, the FetchContent content
// <name> at that local file and its sha256. CMake keeps the first declaration of a name, so the project's own declarations
// (network address) are ignored; options the project gives in its declaration (SOURCE_SUBDIR, patches…) are lost too.
// The file is loaded before the project by CMAKE_PROJECT_TOP_LEVEL_INCLUDES, which CMake reads only as a cache variable:
// CLOSURE_CMAKE_ARGS holds the argument to pass to cmake. A name with several archives is not declared (reported).
func cmakeDeclarations(output, work string, fs []File, e *Environment) error {
	byName := map[string][]File{}
	for _, f := range fs {
		parts := strings.Split(f.Path, "/")
		if len(parts) == 3 && parts[0] == "cmake" {
			byName[parts[1]] = append(byName[parts[1]], f)
		}
	}
	names := make([]string, 0, len(byName))
	for n := range byName {
		names = append(names, n)
	}
	sort.Strings(names)
	var b strings.Builder
	b.WriteString("# Written by closure env: FetchContent contents served from the closure (first declaration wins).\ninclude(FetchContent)\n")
	declared := 0
	for _, n := range names {
		l := byName[n]
		if len(l) != 1 {
			e.Uncovered = append(e.Uncovered, fmt.Sprintf("cmake: %s has %d archives, not declared", n, len(l)))
			continue
		}
		p := filepath.Join(output, "deps", filepath.FromSlash(l[0].Path))
		fmt.Fprintf(&b, "FetchContent_Declare(%s URL %s URL_HASH SHA256=%s)\n", cmakeArgument(n), cmakeArgument("file://"+p), l[0].SHA256)
		declared++
	}
	if declared == 0 {
		return nil
	}
	d := filepath.Join(work, "cmake")
	if err := os.MkdirAll(d, 0o755); err != nil {
		return err
	}
	p := filepath.Join(d, "closure.cmake")
	if err := os.WriteFile(p, []byte(b.String()), 0o644); err != nil {
		return err
	}
	e.place("CLOSURE_CMAKE_ARGS", "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES="+p)
	e.Written = append(e.Written, p)
	return nil
}
