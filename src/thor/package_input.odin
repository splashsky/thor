package thor

import "../driver"
import "../platform"

@(private="package")
Package_Input_Result :: enum {Not_Directory, Found, Failed}

// The returned name and bytes borrow the supplied buffers until their reuse.
@(private="package", require_results)
package_source :: proc(fs: platform.File_System, path, suffix: string, contents, identities: []u8) -> (Package_Input_Result, string, int) {
	probe: [1]platform.Directory_Entry
	probe_names: [4096]u8
	_, probe_error := fs.list_directory(path, probe[:], probe_names[:])
	if probe_error != .None && probe_error != .Too_Many {return .Not_Directory, "", 0}
	if suffix == "" {return .Failed, "", 0}
	files: [1]driver.Discovery_File
	entries: [1024]platform.Directory_Entry
	names: [65536]u8
	path_scratch: [8192]u8
	result := driver.discover_sources(fs, path, suffix, files[:], identities, contents, entries[:], names[:], path_scratch[:])
	if result.error != .None || result.truncated || result.files != 1 {return .Failed, "", 0}
	return .Found, files[0].identity, len(files[0].bytes)
}
