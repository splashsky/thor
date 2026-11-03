package platform

import "core:os"
import "core:testing"

// Scratch directories live beside the test run with one directory per test,
// because the runner executes tests on parallel threads. Every test removes
// its own directory even on failure, so the repository never keeps generated
// files. Directories never shared between tests never race.
@(private="package")
setup_scratch :: proc(t: ^testing.T, dir: string) -> bool {
	remove_tree(dir)
	os.remove(dir)
	if err := os.make_directory(dir); err != nil {
		testing.expect(t, false, "could not create scratch directory")
		return false
	}
	return true
}

@(private="package")
teardown_scratch :: proc(dir: string) {
	remove_tree(dir)
	os.remove(dir)
}

@(private="package")
remove_tree :: proc(path: string) {
	entries := make([]Directory_Entry, 64)
	defer delete(entries)
	pool := make([]u8, 4096)
	defer delete(pool)
	count, _ := list_directory(path, entries, pool)
	for entry in entries[:count] {
		child := make([]u8, len(path) + 1 + len(entry.name))
		defer delete(child)
		copy(child, path)
		child[len(path)] = '/'
		copy(child[len(path) + 1:], entry.name)
		full := string(child)
		if entry.kind == .Directory {
			remove_tree(full)
			os.remove(full)
		} else {
			os.remove(full)
		}
	}
}

@(private="package")
scratch_child :: proc(buffer: []u8, dir: string, name: string) -> string {
	n := copy(buffer, dir)
	buffer[n] = '/'
	copy(buffer[n + 1:], name)
	return string(buffer[:n + 1 + len(name)])
}

@(test)
list_empty_directory_reports_zero :: proc(t: ^testing.T) {
	dir :: "file_scratch_list_empty"
	if !setup_scratch(t, dir) {
		return
	}
	defer teardown_scratch(dir)
	entries := make([]Directory_Entry, 8)
	defer delete(entries)
	pool := make([]u8, 256)
	defer delete(pool)
	count, err := list_directory(dir, entries, pool)
	testing.expect_value(t, err, File_Error.None)
	testing.expect_value(t, count, 0)
}

@(test)
list_entries_sorted_with_kinds :: proc(t: ^testing.T) {
	dir :: "file_scratch_list_sorted"
	if !setup_scratch(t, dir) {
		return
	}
	defer teardown_scratch(dir)
	child := make([]u8, 256)
	defer delete(child)
	if err := os.write_entire_file(scratch_child(child, dir, "b.odin"), "b"); err != nil {
		testing.expect(t, false, "could not write b.odin")
		return
	}
	if err := os.write_entire_file(scratch_child(child, dir, "a.odin"), "a"); err != nil {
		testing.expect(t, false, "could not write a.odin")
		return
	}
	if err := os.make_directory(scratch_child(child, dir, "c")); err != nil {
		testing.expect(t, false, "could not create subdirectory")
		return
	}
	entries := make([]Directory_Entry, 8)
	defer delete(entries)
	pool := make([]u8, 256)
	defer delete(pool)
	count, err := list_directory(dir, entries, pool)
	testing.expect_value(t, err, File_Error.None)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, entries[0].name, "a.odin")
	testing.expect_value(t, entries[1].name, "b.odin")
	testing.expect_value(t, entries[2].name, "c")
	testing.expect_value(t, entries[0].kind, Entry_Kind.File)
	testing.expect_value(t, entries[1].kind, Entry_Kind.File)
	testing.expect_value(t, entries[2].kind, Entry_Kind.Directory)
}

@(test)
list_missing_directory_reports_not_found :: proc(t: ^testing.T) {
	entries := make([]Directory_Entry, 8)
	defer delete(entries)
	pool := make([]u8, 256)
	defer delete(pool)
	count, err := list_directory("file_scratch_no_such_dir", entries, pool)
	testing.expect_value(t, err, File_Error.Not_Found)
	testing.expect_value(t, count, 0)
}

when ODIN_OS == .Windows {
	@(test)
	list_directory_distinguishes_invalid_and_non_directory_paths :: proc(t: ^testing.T) {
		dir :: "file_scratch_path_errors"
		if !setup_scratch(t, dir) {return}
		defer teardown_scratch(dir)
		path: [256]u8
		file := scratch_child(path[:], dir, "data.txt")
		if os.write_entire_file(file, "data") != nil {testing.expect(t, false); return}
		entries: [1]Directory_Entry
		pool: [256]u8
		_, missing := list_directory("file_scratch_path_errors/missing", entries[:], pool[:])
		_, parent := list_directory("file_scratch_path_errors/missing/child", entries[:], pool[:])
		_, non_directory := list_directory(file, entries[:], pool[:])
		_, child := list_directory("file_scratch_path_errors/data.txt/child", entries[:], pool[:])
		_, device := list_directory("file_scratch_path_errors/NUL", entries[:], pool[:])
		testing.expect_value(t, missing, File_Error.Not_Found)
		testing.expect_value(t, parent, File_Error.Invalid_Path)
		testing.expect_value(t, non_directory, File_Error.Not_Directory)
		testing.expect_value(t, child, File_Error.Invalid_Path)
		testing.expect_value(t, device, File_Error.Invalid_Path)
	}
}

@(test)
list_small_buffers_stop_with_too_many :: proc(t: ^testing.T) {
	dir :: "file_scratch_list_small"
	if !setup_scratch(t, dir) {
		return
	}
	defer teardown_scratch(dir)
	child := make([]u8, 256)
	defer delete(child)
	if err := os.write_entire_file(scratch_child(child, dir, "a.odin"), "a"); err != nil {
		testing.expect(t, false, "could not write a.odin")
		return
	}
	if err := os.write_entire_file(scratch_child(child, dir, "b.odin"), "b"); err != nil {
		testing.expect(t, false, "could not write b.odin")
		return
	}
	one := make([]Directory_Entry, 1)
	defer delete(one)
	pool := make([]u8, 256)
	defer delete(pool)
	count, err := list_directory(dir, one, pool)
	testing.expect_value(t, err, File_Error.Too_Many)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, one[0].name, "a.odin")

	entries := make([]Directory_Entry, 8)
	defer delete(entries)
	tiny := make([]u8, 2)
	defer delete(tiny)
	count, err = list_directory(dir, entries, tiny)
	testing.expect_value(t, err, File_Error.Too_Many)
	testing.expect_value(t, count, 0)
}

@(test)
list_empty_path_reports_invalid :: proc(t: ^testing.T) {
	entries := make([]Directory_Entry, 8)
	defer delete(entries)
	pool := make([]u8, 256)
	defer delete(pool)
	count, err := list_directory("", entries, pool)
	testing.expect_value(t, err, File_Error.Invalid_Path)
	testing.expect_value(t, count, 0)
}

@(test)
read_file_round_trip :: proc(t: ^testing.T) {
	dir :: "file_scratch_read_round"
	if !setup_scratch(t, dir) {
		return
	}
	defer teardown_scratch(dir)
	child := make([]u8, 256)
	defer delete(child)
	path := scratch_child(child, dir, "hello.odin")
	want := "package hello"
	if err := os.write_entire_file(path, want); err != nil {
		testing.expect(t, false, "could not write scratch file")
		return
	}
	out := make([]u8, 64)
	defer delete(out)
	n, err := read_file(path, out)
	testing.expect_value(t, err, File_Error.None)
	testing.expect_value(t, n, len(want))
	testing.expect_value(t, string(out[:n]), want)
}

@(test)
read_file_small_buffer_reports_too_large :: proc(t: ^testing.T) {
	dir :: "file_scratch_read_small"
	if !setup_scratch(t, dir) {
		return
	}
	defer teardown_scratch(dir)
	child := make([]u8, 256)
	defer delete(child)
	path := scratch_child(child, dir, "big.odin")
	if err := os.write_entire_file(path, "0123456789"); err != nil {
		testing.expect(t, false, "could not write scratch file")
		return
	}
	out := make([]u8, 3)
	defer delete(out)
	n, err := read_file(path, out)
	testing.expect_value(t, err, File_Error.Too_Large)
	testing.expect_value(t, n, 3)
	testing.expect_value(t, string(out[:]), "012")
}

@(test)
read_file_missing_and_empty_paths :: proc(t: ^testing.T) {
	out := make([]u8, 16)
	defer delete(out)
	n, err := read_file("file_scratch_no_such_file.odin", out)
	testing.expect_value(t, err, File_Error.Not_Found)
	testing.expect_value(t, n, 0)
	n, err = read_file("", out)
	testing.expect_value(t, err, File_Error.Invalid_Path)
	testing.expect_value(t, n, 0)
}

@(test)
canonicalize_yields_stable_absolute_identity :: proc(t: ^testing.T) {
	dir :: "file_scratch_canonicalize"
	if !setup_scratch(t, dir) {
		return
	}
	defer teardown_scratch(dir)
	child := make([]u8, 256)
	defer delete(child)
	path := scratch_child(child, dir, "id.odin")
	if err := os.write_entire_file(path, "x"); err != nil {
		testing.expect(t, false, "could not write scratch file")
		return
	}
	first := make([]u8, 1024)
	defer delete(first)
	n, err := canonicalize_path(path, first)
	testing.expect_value(t, err, File_Error.None)
	identity := string(first[:n])
	testing.expect(t, n > len(path), "canonical identity should be absolute")
	for i in 0..<n {
		testing.expect(t, first[i] != '\\', "identity must use forward separators")
	}
	second := make([]u8, 1024)
	defer delete(second)
	m, second_err := canonicalize_path(identity, second)
	testing.expect_value(t, second_err, File_Error.None)
	testing.expect_value(t, string(second[:m]), identity)

	small := make([]u8, 2)
	defer delete(small)
	_, small_err := canonicalize_path(path, small)
	testing.expect_value(t, small_err, File_Error.Too_Large)
	_, empty_err := canonicalize_path("", small)
	testing.expect_value(t, empty_err, File_Error.Invalid_Path)
}

@(test)
hash_bytes_is_deterministic_with_known_vectors :: proc(t: ^testing.T) {
	a := "a"
	b := "b"
	pkg := "package thor"
	testing.expect_value(t, hash_bytes(nil), u64(14695981039346656037))
	testing.expect_value(t, hash_bytes(transmute([]u8)a), u64(12638187200555641996))
	again := hash_bytes(transmute([]u8)pkg)
	testing.expect_value(t, again, hash_bytes(transmute([]u8)pkg))
	testing.expect(t, hash_bytes(transmute([]u8)a) != hash_bytes(transmute([]u8)b), "distinct inputs must differ")
}

@(test)
default_file_system_reads_and_hashes :: proc(t: ^testing.T) {
	dir :: "file_scratch_default_fs"
	if !setup_scratch(t, dir) {
		return
	}
	defer teardown_scratch(dir)
	fs := default_file_system()
	child := make([]u8, 256)
	defer delete(child)
	path := scratch_child(child, dir, "fs.odin")
	want := "package fs"
	if err := os.write_entire_file(path, want); err != nil {
		testing.expect(t, false, "could not write scratch file")
		return
	}
	out := make([]u8, 64)
	defer delete(out)
	n, read_err := fs.read_file(path, out)
	testing.expect_value(t, read_err, File_Error.None)
	testing.expect_value(t, fs.hash_bytes(out[:n]), hash_bytes(transmute([]u8)want))
}
