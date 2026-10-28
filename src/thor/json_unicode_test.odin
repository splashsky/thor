package thor

import "core:testing"

@(test)
json_unicode_span_uses_reference_end_column :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nmain :: proc(){ _ = 未知 }\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	encoded, ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil { delete(encoded, context.allocator) }
	testing.expect(t, ok)
	expected := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"main.odin\",\n\t\t\t\t\"offset\": 33,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 21,\n\t\t\t\t\"end_column\": 27\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"Undeclared name: 未知\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
	testing.expect_value(t, string(encoded), expected)
}
