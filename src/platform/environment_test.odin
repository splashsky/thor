package platform

import "core:os"
import "core:testing"

@(test)
environment_reads_caller_owned_bytes :: proc(t: ^testing.T) {
	name := "THOR_PLATFORM_ENVIRONMENT_TEST"
	_ = os.unset_env(name)
	defer _ = os.unset_env(name)
	environment := default_environment()
	buffer: [64]u8
	_, missing := environment.read(name, buffer[:])
	testing.expect_value(t, missing, File_Error.Not_Found)
	testing.expect(t, os.set_env(name, "path-value") == nil)
	size, error := environment.read(name, buffer[:])
	testing.expect_value(t, error, File_Error.None)
	testing.expect_value(t, string(buffer[:size]), "path-value")
	_, invalid := environment.read("", buffer[:])
	testing.expect_value(t, invalid, File_Error.Invalid_Path)
}
