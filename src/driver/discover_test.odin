package driver

import "../platform"
import "core:os"
import "core:testing"

// Discovery tests run the real platform adapter against per-test scratch
// directories, because the runner executes tests on parallel threads. Every
// test removes its own directory even on failure.
@(private="package")
discovery_setup :: proc(t: ^testing.T, dir: string) -> bool {
	discovery_remove_tree(dir)
	os.remove(dir)
	if err := os.make_directory(dir); err != nil {
		testing.expect(t, false, "could not create discovery scratch")
		return false
	}
	return true
}

@(private="package")
discovery_teardown :: proc(dir: string) {
	discovery_remove_tree(dir)
	os.remove(dir)
}

@(private="package")
discovery_remove_tree :: proc(path: string) {
	fs := platform.default_file_system()
	entries := make([]platform.Directory_Entry, 64)
	defer delete(entries)
	pool := make([]u8, 4096)
	defer delete(pool)
	count, _ := fs.list_directory(path, entries, pool)
	for entry in entries[:count] {
		child := make([]u8, len(path) + 1 + len(entry.name))
		defer delete(child)
		copy(child, path)
		child[len(path)] = '/'
		copy(child[len(path) + 1:], entry.name)
		full := string(child)
		if entry.kind == .Directory {
			discovery_remove_tree(full)
			os.remove(full)
		} else {
			os.remove(full)
		}
	}
}

@(private="package")
Discovery_Buffers :: struct {
	files:      [8]Discovery_File,
	identities: [2048]u8,
	contents:   [4096]u8,
	entries:    [16]platform.Directory_Entry,
	names:      [1024]u8,
	paths:      [1024]u8,
}

@(private="package")
discovery_write :: proc(t: ^testing.T, dir: string, name: string, data: string) -> bool {
	child := make([]u8, len(dir) + 1 + len(name))
	defer delete(child)
	copy(child, dir)
	child[len(dir)] = '/'
	copy(child[len(dir) + 1:], name)
	if err := os.write_entire_file(string(child), data); err != nil {
		testing.expect(t, false, "could not write discovery scratch file")
		return false
	}
	return true
}

@(test)
discover_empty_directory_reports_root :: proc(t: ^testing.T) {
	dir :: "discover_scratch_empty"
	if !discovery_setup(t, dir) {
		return
	}
	defer discovery_teardown(dir)
	buffers: Discovery_Buffers
	result := discover_sources(
		platform.default_file_system(),
		dir,
		".odin",
		buffers.files[:],
		buffers.identities[:],
		buffers.contents[:],
		buffers.entries[:],
		buffers.names[:],
		buffers.paths[:],
	)
	testing.expect_value(t, result.error, platform.File_Error.None)
	testing.expect_value(t, result.files, 0)
	testing.expect_value(t, result.skipped, 0)
	testing.expect(t, !result.truncated, "empty directory must not truncate")
	testing.expect(t, len(result.root) > len(dir), "root must be canonical and absolute")
	for i in 0..<len(result.root) {
		testing.expect(t, result.root[i] != '\\', "root must use forward separators")
	}
}

@(test)
discover_selects_suffix_in_identity_order :: proc(t: ^testing.T) {
	dir :: "discover_scratch_sorted"
	if !discovery_setup(t, dir) {
		return
	}
	defer discovery_teardown(dir)
	if !discovery_write(t, dir, "c.odin", "ccc") {
		return
	}
	if !discovery_write(t, dir, "a.odin", "a") {
		return
	}
	if !discovery_write(t, dir, "b.txt", "b") {
		return
	}
	inner := make([]u8, 64)
	defer delete(inner)
	copy(inner, dir)
	copy(inner[len(dir):], "/d")
	if err := os.make_directory(string(inner[:len(dir) + 2])); err != nil {
		testing.expect(t, false, "could not create discovery subdirectory")
		return
	}
	buffers: Discovery_Buffers
	result := discover_sources(
		platform.default_file_system(),
		dir,
		".odin",
		buffers.files[:],
		buffers.identities[:],
		buffers.contents[:],
		buffers.entries[:],
		buffers.names[:],
		buffers.paths[:],
	)
	testing.expect_value(t, result.error, platform.File_Error.None)
	testing.expect_value(t, result.files, 2)
	testing.expect_value(t, result.skipped, 2)
	testing.expect(t, buffers.files[0].identity < buffers.files[1].identity, "identities must sort")
	testing.expect_value(t, buffers.files[0].identity[len(buffers.files[0].identity) - 6:], "a.odin")
	testing.expect_value(t, buffers.files[1].identity[len(buffers.files[1].identity) - 6:], "c.odin")
	testing.expect_value(t, string(buffers.files[0].bytes), "a")
	testing.expect_value(t, string(buffers.files[1].bytes), "ccc")
	testing.expect_value(t, buffers.files[0].digest, platform.hash_bytes(buffers.files[0].bytes))
	testing.expect_value(t, buffers.files[1].digest, platform.hash_bytes(buffers.files[1].bytes))
}

@(test)
discover_empty_suffix_keeps_every_file :: proc(t: ^testing.T) {
	dir :: "discover_scratch_suffix"
	if !discovery_setup(t, dir) {
		return
	}
	defer discovery_teardown(dir)
	if !discovery_write(t, dir, "a.odin", "a") {
		return
	}
	if !discovery_write(t, dir, "b.txt", "b") {
		return
	}
	buffers: Discovery_Buffers
	result := discover_sources(
		platform.default_file_system(),
		dir,
		"",
		buffers.files[:],
		buffers.identities[:],
		buffers.contents[:],
		buffers.entries[:],
		buffers.names[:],
		buffers.paths[:],
	)
	testing.expect_value(t, result.error, platform.File_Error.None)
	testing.expect_value(t, result.files, 2)
	testing.expect_value(t, result.skipped, 0)
}

@(test)
discover_missing_root_reports_not_found :: proc(t: ^testing.T) {
	buffers: Discovery_Buffers
	result := discover_sources(
		platform.default_file_system(),
		"discover_scratch_no_such_dir",
		".odin",
		buffers.files[:],
		buffers.identities[:],
		buffers.contents[:],
		buffers.entries[:],
		buffers.names[:],
		buffers.paths[:],
	)
	testing.expect_value(t, result.error, platform.File_Error.Not_Found)
	testing.expect_value(t, result.files, 0)
	testing.expect_value(t, result.failed_path, "discover_scratch_no_such_dir")
}

@(test)
discover_empty_dir_reports_invalid :: proc(t: ^testing.T) {
	buffers: Discovery_Buffers
	result := discover_sources(
		platform.default_file_system(),
		"",
		".odin",
		buffers.files[:],
		buffers.identities[:],
		buffers.contents[:],
		buffers.entries[:],
		buffers.names[:],
		buffers.paths[:],
	)
	testing.expect_value(t, result.error, platform.File_Error.Invalid_Path)
	testing.expect_value(t, result.files, 0)
}

@(test)
discover_small_file_buffer_truncates :: proc(t: ^testing.T) {
	dir :: "discover_scratch_truncate"
	if !discovery_setup(t, dir) {
		return
	}
	defer discovery_teardown(dir)
	if !discovery_write(t, dir, "a.odin", "a") {
		return
	}
	if !discovery_write(t, dir, "b.odin", "b") {
		return
	}
	buffers: Discovery_Buffers
	result := discover_sources(
		platform.default_file_system(),
		dir,
		".odin",
		buffers.files[:1],
		buffers.identities[:],
		buffers.contents[:],
		buffers.entries[:],
		buffers.names[:],
		buffers.paths[:],
	)
	testing.expect_value(t, result.error, platform.File_Error.None)
	testing.expect(t, result.truncated, "one-slot buffer must truncate two files")
	testing.expect_value(t, result.files, 1)
}

@(test)
discover_oversize_content_truncates :: proc(t: ^testing.T) {
	dir :: "discover_scratch_oversize"
	if !discovery_setup(t, dir) {
		return
	}
	defer discovery_teardown(dir)
	if !discovery_write(t, dir, "big.odin", "0123456789abcdef") {
		return
	}
	buffers: Discovery_Buffers
	result := discover_sources(
		platform.default_file_system(),
		dir,
		".odin",
		buffers.files[:],
		buffers.identities[:],
		buffers.contents[:10],
		buffers.entries[:],
		buffers.names[:],
		buffers.paths[:],
	)
	testing.expect_value(t, result.error, platform.File_Error.None)
	testing.expect(t, result.truncated, "tiny content pool must truncate a larger file")
	testing.expect_value(t, result.files, 0)
}
