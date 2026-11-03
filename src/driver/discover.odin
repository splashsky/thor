package driver

import "../platform"

// Source discovery routes directory enumeration and byte loading through
// the injected platform capability. Lookup stays exactly where it was:
// `assemble_package` still matches imports over supplied paths with no
// filesystem access. Discovery only produces the file set discovery can
// prove: one package directory, regular files, canonical identities,
// contents, and digests in deterministic identity order. Subdirectories,
// non-regular entries, and names outside the requested suffix count as
// skipped, never as errors. Search paths across directories and external
// import targets stay downstream obligations. The result borrows every
// caller buffer; nothing is allocated, so cleanup on every path is caller
// buffer reuse. A failed call reports the platform error with the failing
// path borrowing caller input or the path scratch until the caller reuses it.

Discovery_File :: struct {
	identity: string,
	bytes:    []u8,
	digest:   u64,
}

Discovery_Result :: struct {
	root:        string,
	files:       int,
	skipped:     int,
	truncated:   bool,
	error:       platform.File_Error,
	failed_path: string,
}

@(private="package")
Discovery_Overflow :: enum {None, Files, Identities, Contents, Directory, Path}

discover_sources :: proc(
	fs: platform.File_System,
	dir: string,
	suffix: string,
	files: []Discovery_File,
	identities: []u8,
	contents: []u8,
	entry_scratch: []platform.Directory_Entry,
	name_scratch: []u8,
	path_scratch: []u8,
	config := Build_Config{},
	select_target := false,
) -> Discovery_Result {
	result, _ := discover_sources_into(fs, dir, suffix, files, identities, contents, entry_scratch, name_scratch, path_scratch, config, select_target)
	return result
}

@(private="package")
discover_sources_into :: proc(
	fs: platform.File_System,
	dir: string,
	suffix: string,
	files: []Discovery_File,
	identities: []u8,
	contents: []u8,
	entry_scratch: []platform.Directory_Entry,
	name_scratch: []u8,
	path_scratch: []u8,
	config: Build_Config,
	select_target: bool,
) -> (Discovery_Result, Discovery_Overflow) {
	result: Discovery_Result
	if dir == "" {
		result.error = .Invalid_Path
		return result, .None
	}
	identity_used := 0
	root_length, root_error := fs.canonicalize(dir, identities)
	if root_error != .None {
		result.error = root_error
		result.failed_path = dir
		return result, .Identities if root_error == .Too_Large else .None
	}
	identity_used = root_length
	result.root = string(identities[:root_length])

	count, list_error := fs.list_directory(dir, entry_scratch, name_scratch)
	if list_error != .None {
		result.error = list_error
		result.failed_path = dir
		return result, .Directory if list_error == .Too_Many else .None
	}
	content_used := 0
	overflow := Discovery_Overflow.None
	for entry in entry_scratch[:count] {
		if entry.kind != .File || !has_suffix(entry.name, suffix) || select_target && !select_source_filename(entry.name, suffix, config) {
			result.skipped += 1
			continue
		}
		if result.files >= len(files) {
			result.truncated = true
			overflow = .Files
			break
		}
		candidate, has_candidate := join_path(path_scratch, dir, entry.name)
		if !has_candidate {
			result.truncated = true
			overflow = .Path
			break
		}
		identity_length, identity_error := fs.canonicalize(candidate, identities[identity_used:])
		if identity_error != .None {
			if identity_error == .Too_Large {
				result.truncated = true
				overflow = .Identities
				break
			}
			result.error = identity_error
			result.failed_path = candidate
			return result, .None
		}
		read_length, read_error := fs.read_file(candidate, contents[content_used:])
		if read_error != .None {
			if read_error == .Too_Large {
				result.truncated = true
				overflow = .Contents
				break
			}
			result.error = read_error
			result.failed_path = candidate
			return result, .None
		}
		bytes := contents[content_used:content_used + read_length]
		files[result.files] = Discovery_File{
			string(identities[identity_used:identity_used + identity_length]),
			bytes,
			fs.hash_bytes(bytes),
		}
		result.files += 1
		identity_used += identity_length
		content_used += read_length
	}
	sort_discovery_files(files[:result.files])
	return result, overflow
}

@(private="package", require_results)
has_suffix :: proc(name: string, suffix: string) -> bool {
	if suffix == "" {
		return true
	}
	if len(name) < len(suffix) {
		return false
	}
	return name[len(name) - len(suffix):] == suffix
}

@(private="package", require_results)
join_path :: proc(scratch: []u8, dir: string, name: string) -> (string, bool) {
	separator := 1
	if len(dir) > 0 && (dir[len(dir) - 1] == '/' || dir[len(dir) - 1] == '\\') {
		separator = 0
	}
	if len(dir) + separator + len(name) > len(scratch) {
		return "", false
	}
	copy(scratch, dir)
	at := len(dir)
	if separator == 1 {
		scratch[at] = '/'
		at += 1
	}
	copy(scratch[at:], name)
	return string(scratch[:at + len(name)]), true
}

@(private="package")
sort_discovery_files :: proc(files: []Discovery_File) {
	for i in 1..<len(files) {
		for j := i; j > 0 && files[j].identity < files[j - 1].identity; j -= 1 {
			files[j], files[j - 1] = files[j - 1], files[j]
		}
	}
}
