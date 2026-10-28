package driver

import "core:testing"

@(test)
dynamic_map_feature_does_not_leak_between_files :: proc(t: ^testing.T) {
	enabled: check_case
	accepted, accepted_ok := check_source(t, &enabled, "#+feature dynamic-literals\npackage main\nmain :: proc(){m := map[string]int{\"x\"=1}; _ = m}\n")
	if !accepted_ok { return }
	testing.expect_value(t, accepted.error, Check_Error.None)
	testing.expect_value(t, accepted.diagnostics, 0)
	disabled: check_case
	rejected, rejected_ok := check_source(t, &disabled, "package main\nmain :: proc(){m := map[string]int{\"x\"=1}; _ = m}\n")
	if !rejected_ok { return }
	testing.expect_value(t, rejected.error, Check_Error.None)
	testing.expect_value(t, rejected.diagnostics, 1)
	testing.expect_value(t, disabled.messages[0].message, "Compound literals of dynamic types are disabled by default")
	testing.expect_value(t, len(disabled.messages[0].notes), 2)
}
