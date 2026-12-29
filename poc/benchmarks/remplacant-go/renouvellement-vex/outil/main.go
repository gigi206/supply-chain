// Lit la table des fonctions (pclntab) d'un binaire Go amd64 et liste, pour chaque fonction dont le nom contient un motif,
// les fonctions qui l'appellent (call/jmp rel32) et les références par adresse dans les données. Le binaire n'est jamais exécuté.
package main

import (
	"debug/elf"
	"debug/gosym"
	"encoding/binary"
	"fmt"
	"os"
	"sort"
	"strings"
)

func main() {
	f, err := elf.Open(os.Args[1])
	if err != nil {
		panic(err)
	}
	pcl := f.Section(".gopclntab")
	txt := f.Section(".text")
	pd, _ := pcl.Data()
	td, _ := txt.Data()
	tab, err := gosym.NewTable(nil, gosym.NewLineTable(pd, txt.Addr))
	if err != nil {
		panic(err)
	}
	fmt.Printf("fonctions : %d\n", len(tab.Funcs))
	entree := map[uint64]string{}
	for _, fn := range tab.Funcs {
		entree[fn.Entry] = fn.Name
	}
	appels := map[string]map[string]int{}
	n := 0
	for _, fn := range tab.Funcs {
		if fn.Entry < txt.Addr || fn.End > txt.Addr+uint64(len(td)) {
			continue
		}
		c := td[fn.Entry-txt.Addr : fn.End-txt.Addr]
		for i := 0; i+5 <= len(c); i++ {
			if c[i] != 0xe8 && c[i] != 0xe9 {
				continue
			}
			cible := uint64(int64(fn.Entry) + int64(i) + 5 + int64(int32(binary.LittleEndian.Uint32(c[i+1:]))))
			if nom, ok := entree[cible]; ok && nom != fn.Name {
				if appels[nom] == nil {
					appels[nom] = map[string]int{}
				}
				appels[nom][fn.Name]++
				n++
			}
		}
	}
	fmt.Printf("appels directs relevés : %d\n", n)
	refs := map[uint64][]string{}
	for _, s := range f.Sections {
		if s.Type == elf.SHT_NOBITS || s.Flags&elf.SHF_ALLOC == 0 || s.Name == ".text" || s.Name == ".gopclntab" {
			continue
		}
		d, _ := s.Data()
		for i := 0; i+8 <= len(d); i += 8 {
			v := binary.LittleEndian.Uint64(d[i:])
			if _, ok := entree[v]; ok {
				refs[v] = append(refs[v], fmt.Sprintf("%s+0x%x", s.Name, i))
			}
		}
	}
	for _, motif := range os.Args[2:] {
		fmt.Printf("## %s\n", motif)
		for _, fn := range tab.Funcs {
			if !strings.Contains(fn.Name, motif) {
				continue
			}
			var l []string
			for a := range appels[fn.Name] {
				l = append(l, a)
			}
			sort.Strings(l)
			fmt.Printf("%s\n   appelée par : %s\n   adresse en données : %d\n", fn.Name, strings.Join(l, ", "), len(refs[fn.Entry]))
		}
	}
}
