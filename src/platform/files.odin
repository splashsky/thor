package platform

import "core:io"
import "core:os"

// Filesystem access for source discovery and loading. Every operation takes
// caller buffers and never retains them: names and paths borrow the pools
// passed in, and adapter-internal allocations (directory reads, absolute
// path resolution) are released before returning. Symbolic links are never
// followed, so directory walks cannot loop through them. Directory entries
// sort by name bytes for deterministic order on every platform. Failures
// report missing paths, invalid paths, non-directories, unreadable directories
// and caller-buffer exhaustion separately. Unclassified operating-system and
// allocation failures report IO. Digests are plain FNV-1a 64 change-detection
// hashes, never cryptographic identities.

File_Error :: enum {
	None,
	Not_Found,
	Too_Large,
	Too_Many,
	Invalid_Path,
	Not_Directory,
	Directory_Unreadable,
	IO,
}

Entry_Kind :: enum {
	File,
	Directory,
	Other,
}

Directory_Entry :: struct {
	name: string,
	kind: Entry_Kind,
}

File_System :: struct {
	list_directory: proc(path: string, entries: []Directory_Entry, name_pool: []u8) -> (int, File_Error),
	read_file:      proc(path: string, out: []u8) -> (int, File_Error),
	canonicalize:   proc(path: string, out: []u8) -> (int, File_Error),
	hash_bytes:     proc(data: []u8) -> u64,
}

Environment :: struct {
	read: proc(name: string, out: []u8) -> (int, File_Error),
}

@(require_results)
default_environment :: proc() -> Environment {
	return Environment{read_environment}
}

@(private="package", require_results)
read_environment :: proc(name: string, out: []u8) -> (int, File_Error) {
	if name == "" {
		return 0, .Invalid_Path
	}
	value, error := os.lookup_env(out, name)
	if error == nil {
		return len(value), .None
	}
	if general, ok := error.(os.General_Error); ok && general == .Env_Var_Not_Found {
		return 0, .Not_Found
	}
	if io_error, ok := error.(io.Error); ok && io_error == .Buffer_Full {
		return 0, .Too_Large
	}
	return 0, .IO
}

@(require_results)
default_file_system :: proc() -> File_System {
	return File_System{list_directory, read_file, canonicalize_path, hash_bytes}
}

@(private="package", require_results)
map_os_error :: proc(err: os.Error) -> File_Error {
	if err == nil {
		return .None
	}
	if general, is_general := err.(os.General_Error); is_general && general == .Not_Exist {
		return .Not_Found
	}
	return .IO
}

@(private="package", require_results)
map_entry_kind :: proc(info: os.File_Info) -> Entry_Kind {
	#partial switch info.type {
	case .Regular:
		return .File
	case .Directory:
		return .Directory
	}
	return .Other
}

// Lists one directory level into caller entries with names in the caller
// pool, sorted by name bytes. Dot entries never appear. Stops with Too_Many
// when either caller buffer fills, keeping recorded entries valid.
list_directory :: proc(path: string, entries: []Directory_Entry, name_pool: []u8) -> (int, File_Error) {
	if path == "" {
		return 0, .Invalid_Path
	}
	when ODIN_OS == .Windows {
		if error := windows_directory_error(path, false); error != .None {
			return 0, error
		}
	}
	handle, open_error := os.open(path)
	if open_error != nil {
		when ODIN_OS == .Windows {
			if error := windows_directory_error(path, true); error != .None {
				return 0, error
			}
		}
		return 0, map_os_error(open_error)
	}
	defer os.close(handle)
	infos, read_error := os.read_directory(handle, -1, context.allocator)
	if read_error != nil {
		when ODIN_OS == .Windows {
			if error := windows_directory_error(path, true); error != .None {
				return 0, error
			}
		}
		if general, ok := read_error.(os.General_Error); ok && general == .Invalid_Dir {
			return 0, .Not_Directory
		}
		return 0, map_os_error(read_error)
	}
	defer {
		for info in infos {
			os.file_info_delete(info, context.allocator)
		}
		delete(infos, context.allocator)
	}
	count := 0
	used := 0
	for info in infos {
		if info.name == "." || info.name == ".." {
			continue
		}
		if count >= len(entries) || used + len(info.name) > len(name_pool) {
			sort_directory_entries(entries[:count])
			return count, .Too_Many
		}
		copy(name_pool[used:], info.name)
		entries[count] = Directory_Entry{string(name_pool[used:used + len(info.name)]), map_entry_kind(info)}
		count += 1
		used += len(info.name)
	}
	sort_directory_entries(entries[:count])
	return count, .None
}

@(private="package")
sort_directory_entries :: proc(entries: []Directory_Entry) {
	for i in 1..<len(entries) {
		for j := i; j > 0 && entries[j].name < entries[j - 1].name; j -= 1 {
			entries[j], entries[j - 1] = entries[j - 1], entries[j]
		}
	}
}

// Reads one regular file into the caller buffer. Files larger than the
// buffer fail with Too_Large; concurrent growth past the buffer fails the
// same way rather than truncating.
read_file :: proc(path: string, out: []u8) -> (int, File_Error) {
	if path == "" {
		return 0, .Invalid_Path
	}
	handle, open_error := os.open(path)
	if open_error != nil {
		return 0, map_os_error(open_error)
	}
	defer os.close(handle)
	total := 0
	for total < len(out) {
		n, read_error := os.read(handle, out[total:])
		total += n
		if is_end_of_file(read_error) {
			return total, .None
		}
		if read_error != nil {
			return total, map_os_error(read_error)
		}
		if n == 0 {
			return total, .None
		}
	}
	probe := [1]u8{}
	n, read_error := os.read(handle, probe[:])
	if is_end_of_file(read_error) {
		return total, .None
	}
	if read_error != nil {
		return total, map_os_error(read_error)
	}
	if n > 0 {
		return total, .Too_Large
	}
	return total, .None
}

@(private="package", require_results)
is_end_of_file :: proc(err: os.Error) -> bool {
	if end, is_io := err.(io.Error); is_io && end == .EOF {
		return true
	}
	return false
}

// Resolves an absolute identity with forward separators into the caller
// buffer. Byte-exact apart from separators: no case folding, no symlink
// resolution beyond what the operating system already applies.
canonicalize_path :: proc(path: string, out: []u8) -> (int, File_Error) {
	if path == "" {
		return 0, .Invalid_Path
	}
	absolute, absolute_error := os.get_absolute_path(path, context.allocator)
	if absolute_error != nil {
		return 0, map_os_error(absolute_error)
	}
	defer delete(absolute)
	if len(absolute) > len(out) {
		return 0, .Too_Large
	}
	for i in 0..<len(absolute) {
		c := absolute[i]
		out[i] = '/' if c == '\\' else c
	}
	return len(absolute), .None
}

// FNV-1a over 64 bits. Deterministic across runs and platforms; change
// detection only, never a security or identity claim.
hash_bytes :: proc(data: []u8) -> u64 {
	hash: u64 = 14695981039346656037
	for byte in data {
		hash = (hash ~ u64(byte)) * 1099511628211
	}
	return hash
}
