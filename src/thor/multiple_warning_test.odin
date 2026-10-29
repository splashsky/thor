package thor

import "core:testing"

@(test)
separate_regions_keep_all_warnings :: proc(t: ^testing.T) {
	text := "package main\nA :: struct #field_align(2) {x: u8}\nB :: struct #field_align(2) {y: u8}\nmain :: proc() {}\n"
	bundle := check_text("main.odin", text, context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.has_errors, false)
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, bundle.finding_count, 2)
	encoded, ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil {delete(encoded, context.allocator)}
	testing.expect(t, ok)
	if ok {
		testing.expect_value(t, bundle.messages[0].primary.start, u64(26))
		testing.expect_value(t, bundle.messages[1].primary.start, u64(62))
	}
}
