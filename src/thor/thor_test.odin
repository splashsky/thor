package thor

import "core:testing"

@(test)
arguments_require_check_and_path :: proc(t: ^testing.T) {
	_, missing_command := parse_arguments([]string{"thor"})
	testing.expect_value(t, missing_command, Argument_Error.Missing_Command)
	_, unknown_command := parse_arguments([]string{"thor", "build"})
	testing.expect_value(t, unknown_command, Argument_Error.Unknown_Command)
	_, missing_path := parse_arguments([]string{"thor", "check"})
	testing.expect_value(t, missing_path, Argument_Error.Missing_Path)
	_, extra_arguments := parse_arguments([]string{"thor", "check", "a.odin", "b.odin"})
	testing.expect_value(t, extra_arguments, Argument_Error.Extra_Arguments)
	parsed, no_error := parse_arguments([]string{"thor", "check", "main.odin"})
	testing.expect_value(t, no_error, Argument_Error.None)
	testing.expect_value(t, parsed.command, "check")
	testing.expect_value(t, parsed.path, "main.odin")
}

@(test)
clean_source_checks_without_findings :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nmain :: proc() {\n}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 0)
	testing.expect_value(t, bundle.has_errors, false)
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, exit_for(&bundle), EXIT_CLEAN)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect_value(t, len(rendered), 0)
}

@(test)
broken_source_reports_findings :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nbad :: ;\ngood :: 1\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.finding_count > 0)
	testing.expect_value(t, bundle.has_errors, true)
	testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect(t, len(rendered) > 0)
}

@(test)
lexical_findings_survive_with_content :: proc(t: ^testing.T) {
	head := "package main\n"
	tail := "\nmain :: proc() {\n}\n"
	buffer := make([]u8, len(head)+3+len(tail), context.allocator)
	defer delete(buffer, context.allocator)
	copy(buffer, head)
	buffer[len(head)] = 0xef
	buffer[len(head)+1] = 0xbb
	buffer[len(head)+2] = 0xbf
	copy(buffer[len(head)+3:], tail)
	bundle := check_text("main.odin", string(buffer), context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	testing.expect_value(t, bundle.messages[0].code, "LEX003")
	testing.expect_value(t, bundle.has_errors, true)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect(t, len(rendered) > 0)
}

@(test)
body_findings_survive_discharge :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nmain :: proc() {\nx := ;\n}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	testing.expect_value(t, bundle.has_errors, true)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect(t, len(rendered) > 0)
}
