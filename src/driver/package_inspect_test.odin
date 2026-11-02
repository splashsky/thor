package driver

import "../source"
import "core:testing"

@(test)
package_inspection_retains_names_and_imports :: proc(t: ^testing.T) {
	bundle := check_text("pkg/main.odin", "package main\nimport f \"./sub\"\nmain :: proc() {}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 7)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, !bundle.excluded)
	testing.expect_value(t, bundle.package_name, "main")
	testing.expect_value(t, bundle.package_span, source.Span{7, 0, 0})
	testing.expect_value(t, bundle.package_name_span, source.Span{7, 8, 8})
	if !testing.expect_value(t, len(bundle.imports), 1) {return}
	testing.expect_value(t, bundle.imports[0].path, "./sub")
	testing.expect_value(t, bundle.imports[0].alias, "f")
	testing.expect_value(t, bundle.import_starts[0], source.Span{7, 13, 13})
}

@(test)
package_inspection_excludes_ignore_before_discharge :: proc(t: ^testing.T) {
	bundle := check_text("pkg/ignored.odin", "#+ignore\npackage main\nbad :: )\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.excluded)
	testing.expect_value(t, bundle.finding_count, 0)
}

@(test)
retained_single_file_checks_without_reparsing :: proc(t: ^testing.T) {
	text := "package main\nmain :: proc() { #assert(false) }\n"
	legacy := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, ".odin")
	defer check_free(&legacy)
	retained := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&retained)
	check_retained(&retained, ".odin", Build_Config{"windows", "amd64"})
	testing.expect_value(t, retained.tool_failure, legacy.tool_failure)
	testing.expect_value(t, retained.has_errors, legacy.has_errors)
	testing.expect_value(t, retained.complete, legacy.complete)
	testing.expect_value(t, retained.finding_count, legacy.finding_count)
	if retained.finding_count > 0 && legacy.finding_count > 0 {
		testing.expect_value(t, retained.messages[0].message, legacy.messages[0].message)
	}

	@(test)
	package_grammar_owns_diagnostics_in_its_completed_regions :: proc(t: ^testing.T) {
		bundle := check_text("pkg/main.odin", "package main\na :: ) ; b :: )\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true)
		defer check_free(&bundle)
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, bundle.finding_count, 2)
		if bundle.finding_count == 2 {
			testing.expect_value(t, bundle.messages[0].message, "Syntax Error: Expected an operand")
			testing.expect_value(t, bundle.messages[1].message, "Syntax Error: Expected an operand")
			testing.expect(t, bundle.messages[0].primary.start < bundle.messages[1].primary.start)
		}

		@(test)
		package_outline_retains_delimiters_outside_grammar_regions :: proc(t: ^testing.T) {
			bundle := check_text("pkg/main.odin", "package main\nimport )\na :: )\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true)
			defer check_free(&bundle)
			testing.expect_value(t, bundle.tool_failure, "")
			outline_delimiters, grammar_operands := 0, 0
			for message in bundle.messages[:bundle.finding_count] {
				if message.code == "PAR011" {outline_delimiters += 1}
				if message.code == "PAR013" {grammar_operands += 1}
			}
			testing.expect_value(t, outline_delimiters, 1)
			testing.expect_value(t, grammar_operands, 1)
		}
	}
}
