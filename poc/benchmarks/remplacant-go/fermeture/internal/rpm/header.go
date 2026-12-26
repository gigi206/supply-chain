// Package rpm reads the headers of verified .rpm files (dependencies, files, metadata), orders versions as rpmvercmp,
// matches dependencies as rpm does, and writes the repodata that dnf reads (primary, filelists, other, repomd), as
// createrepo_c does. It runs nothing: no rpm, no createrepo_c.
package rpm

import (
	"bytes"
	"encoding/binary"
	"fmt"
)

// Header tags (rpm's rpmtag.h).
const (
	tagName, tagVersion, tagRelease, tagEpoch                   = 1000, 1001, 1002, 1003
	tagSummary, tagDescription, tagBuildTime                    = 1004, 1005, 1006
	tagBuildHost, tagSize, tagVendor, tagLicense                = 1007, 1009, 1011, 1014
	tagPackager, tagGroup, tagURL, tagArch                      = 1015, 1016, 1020, 1022
	tagFileModes, tagFileFlags, tagSourceRPM                    = 1030, 1037, 1044
	tagArchiveSize                                              = 1046
	tagProvideName, tagRequireFlags, tagRequireName             = 1047, 1048, 1049
	tagRequireVersion                                           = 1050
	tagConflictFlags, tagConflictName                           = 1053, 1054
	tagConflictVersion, tagObsoleteName                         = 1055, 1090
	tagProvideFlags, tagProvideVersion                          = 1112, 1113
	tagObsoleteFlags, tagObsoleteVersion                        = 1114, 1115
	tagDirIndexes, tagBaseNames, tagDirNames                    = 1116, 1117, 1118
	tagLongSize                                                 = 5009
	tagRecommendName, tagRecommendVersion                       = 5046, 5047
	tagRecommendFlags                                           = 5048
	tagSuggestName, tagSuggestVersion, tagSuggestFlags          = 5049, 5050, 5051
	tagSupplementName, tagSupplementVersion, tagSupplementFlags = 5052, 5053, 5054
	tagEnhanceName, tagEnhanceVersion, tagEnhanceFlags          = 5055, 5056, 5057

	sigPayloadSize     = 1007
	sigLongArchiveSize = 271
)

// Dependency flags (rpmds.h).
const (
	SenseLess       = 0x02
	SenseGreater    = 0x04
	SenseEqual      = 0x08
	sensePrereq     = 0x40
	sensePosttrans  = 0x20
	sensePretrans   = 0x80
	senseKeyring    = 1 << 26
	senseScriptPre  = 0x200
	senseScriptPost = 0x400
	senseRpmlib     = 0x1000000
	fileGhost       = 0x40
)

type entry struct {
	kind, count uint32
	data        []byte // from the entry's offset to the end of the store
}

type header map[uint32]entry

// readHeader parses one header structure at off; it returns the header and the offset just after it.
func readHeader(b []byte, off int) (header, int, error) {
	if off+16 > len(b) || !bytes.Equal(b[off:off+3], []byte{0x8e, 0xad, 0xe8}) {
		return nil, 0, fmt.Errorf("rpm: header magic")
	}
	n, size := int(binary.BigEndian.Uint32(b[off+8:])), int(binary.BigEndian.Uint32(b[off+12:]))
	start := off + 16 + 16*n
	if n > 1<<16 || size > 256<<20 || start+size > len(b) {
		return nil, 0, fmt.Errorf("rpm: header size")
	}
	h := header{}
	for i := 0; i < n; i++ {
		e := b[off+16+16*i:]
		tag, kind := binary.BigEndian.Uint32(e), binary.BigEndian.Uint32(e[4:])
		o, count := int(binary.BigEndian.Uint32(e[8:])), binary.BigEndian.Uint32(e[12:])
		if o > size {
			return nil, 0, fmt.Errorf("rpm: tag %d out of the store", tag)
		}
		h[tag] = entry{kind: kind, count: count, data: b[start+o : start+size]}
	}
	return h, start + size, nil
}

func (h header) strings(tag uint32) []string {
	e, ok := h[tag]
	if !ok || (e.kind != 6 && e.kind != 8 && e.kind != 9) {
		return nil
	}
	var r []string
	d := e.data
	for i := uint32(0); i < e.count; i++ {
		z := bytes.IndexByte(d, 0)
		if z < 0 {
			return r
		}
		r = append(r, string(d[:z]))
		d = d[z+1:]
		if e.kind == 6 {
			break
		}
	}
	return r
}

func (h header) str(tag uint32) string {
	if s := h.strings(tag); len(s) > 0 {
		return s[0] // an i18n string: the first (C locale) value
	}
	return ""
}

func (h header) ints(tag uint32) []uint64 {
	e, ok := h[tag]
	if !ok {
		return nil
	}
	w := map[uint32]int{3: 2, 4: 4, 5: 8}[e.kind]
	if w == 0 || len(e.data) < w*int(e.count) {
		return nil
	}
	r := make([]uint64, e.count)
	for i := range r {
		switch w {
		case 2:
			r[i] = uint64(binary.BigEndian.Uint16(e.data[2*i:]))
		case 4:
			r[i] = uint64(binary.BigEndian.Uint32(e.data[4*i:]))
		case 8:
			r[i] = binary.BigEndian.Uint64(e.data[8*i:])
		}
	}
	return r
}

func (h header) int(tag uint32) (uint64, bool) {
	if v := h.ints(tag); len(v) > 0 {
		return v[0], true
	}
	return 0, false
}

// Dep is one dependency (provide, require…): name, flags, and [epoch:]version[-release].
type Dep struct {
	Name  string
	Flags uint32
	EVR   string
}

// Pre tells whether a require is needed before installation (the "pre" attribute of createrepo_c): rpm's
// isLegacyPreReq or isInstallPreReq (PREREQ, or one of POSTTRANS, PRETRANS, SCRIPT_PRE, SCRIPT_POST, RPMLIB, KEYRING).
func (d Dep) Pre() bool {
	return d.Flags&(sensePrereq|sensePosttrans|sensePretrans|senseScriptPre|senseScriptPost|senseRpmlib|senseKeyring) != 0
}

// File is one file of the payload.
type File struct {
	Path  string
	Dir   bool
	Ghost bool
}

// Package is what the repodata and the SBOM need from an rpm.
type Package struct {
	Name, Version, Release, Arch, Summary, Description, Packager, URL, BuildHost, License, Vendor, Group, SourceRPM string
	Epoch                                                                                                           string // "0" when absent
	HasEpoch                                                                                                        bool
	BuildTime, InstalledSize, ArchiveSize                                                                           uint64
	HeaderStart, HeaderEnd                                                                                          int
	Provides, Requires, Conflicts, Obsoletes, Recommends, Suggests, Supplements, Enhances                           []Dep
	Files                                                                                                           []File
}

// EVR returns epoch:version-release.
func (p Package) EVR() string { return p.Epoch + ":" + p.Version + "-" + p.Release }

// Read parses the lead, the signature header and the main header of an rpm.
func Read(b []byte) (Package, error) {
	var p Package
	if len(b) < 96 || !bytes.Equal(b[:4], []byte{0xed, 0xab, 0xee, 0xdb}) {
		return p, fmt.Errorf("rpm: not an rpm file")
	}
	sig, end, err := readHeader(b, 96)
	if err != nil {
		return p, err
	}
	if r := end % 8; r != 0 {
		end += 8 - r
	}
	h, hend, err := readHeader(b, end)
	if err != nil {
		return p, err
	}
	p.HeaderStart, p.HeaderEnd = end, hend
	p.Name, p.Version, p.Release, p.Arch = h.str(tagName), h.str(tagVersion), h.str(tagRelease), h.str(tagArch)
	if p.Name == "" || p.Version == "" || p.Release == "" || p.Arch == "" {
		return p, fmt.Errorf("rpm: name, version, release or arch missing")
	}
	p.Epoch = "0"
	if e, ok := h.int(tagEpoch); ok {
		p.Epoch, p.HasEpoch = fmt.Sprint(e), true
	}
	if _, ok := h[1022]; ok && h.str(tagSourceRPM) == "" {
		p.Arch = "src" // a source package has no SOURCERPM
	}
	p.Summary, p.Description, p.Packager, p.URL = h.str(tagSummary), h.str(tagDescription), h.str(tagPackager), h.str(tagURL)
	p.BuildHost, p.License, p.Vendor, p.Group, p.SourceRPM = h.str(tagBuildHost), h.str(tagLicense), h.str(tagVendor), h.str(tagGroup), h.str(tagSourceRPM)
	p.BuildTime, _ = h.int(tagBuildTime)
	if v, ok := h.int(tagLongSize); ok {
		p.InstalledSize = v
	} else {
		p.InstalledSize, _ = h.int(tagSize)
	}
	if v, ok := sig.int(sigLongArchiveSize); ok {
		p.ArchiveSize = v
	} else if v, ok := sig.int(sigPayloadSize); ok {
		p.ArchiveSize = v
	} else {
		p.ArchiveSize, _ = h.int(tagArchiveSize)
	}
	deps := func(n, f, v uint32) []Dep {
		names, flags, evrs := h.strings(n), h.ints(f), h.strings(v)
		var r []Dep
		for i, x := range names {
			d := Dep{Name: x}
			if i < len(flags) {
				d.Flags = uint32(flags[i])
			}
			if i < len(evrs) {
				d.EVR = evrs[i]
			}
			r = append(r, d)
		}
		return r
	}
	p.Provides = deps(tagProvideName, tagProvideFlags, tagProvideVersion)
	p.Requires = deps(tagRequireName, tagRequireFlags, tagRequireVersion)
	p.Conflicts = deps(tagConflictName, tagConflictFlags, tagConflictVersion)
	p.Obsoletes = deps(tagObsoleteName, tagObsoleteFlags, tagObsoleteVersion)
	p.Recommends = deps(tagRecommendName, tagRecommendFlags, tagRecommendVersion)
	p.Suggests = deps(tagSuggestName, tagSuggestFlags, tagSuggestVersion)
	p.Supplements = deps(tagSupplementName, tagSupplementFlags, tagSupplementVersion)
	p.Enhances = deps(tagEnhanceName, tagEnhanceFlags, tagEnhanceVersion)
	dirs, bases, idx := h.strings(tagDirNames), h.strings(tagBaseNames), h.ints(tagDirIndexes)
	modes, fflags := h.ints(tagFileModes), h.ints(tagFileFlags)
	for i, b := range bases {
		if i >= len(idx) || idx[i] >= uint64(len(dirs)) {
			return p, fmt.Errorf("rpm: file list inconsistent")
		}
		f := File{Path: dirs[idx[i]] + b}
		if i < len(modes) && modes[i]&0o170000 == 0o040000 {
			f.Dir = true
		}
		if i < len(fflags) && fflags[i]&fileGhost != 0 {
			f.Ghost = true
		}
		p.Files = append(p.Files, f)
	}
	return p, nil
}
