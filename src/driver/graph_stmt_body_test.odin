package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_procedure_body_assigns_resolved_globals :: proc(t: ^testing.T) {
	text := "package p\nS :: struct {value: int}\nx: int\na: [2]int\ns: S\nf :: proc \"contextless\" () {x = 1; x += 2; a[0] = x; s.value = a[0]}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	procedure := syntax.Node_ID(0)
	for node, i in nodes {
		if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1); break}
	}
	if !testing.expect(t, procedure != 0) {return}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	declarations: [5]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 5) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
	}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
	files[0].text_reader = {user_data = &bundle, decode = graph_decode_text_literal}
	messages: [2]diagnostic.Message
	text_buffer: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
		retention_owner = declarations[4].symbol, declaration_files = files[:],
		description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}
	report: semantic.Uncovered_Report
	error := semantic.retained_check_procedure_body(input, &report)
	testing.expectf(t, error == .None, "got %v, first %v at %v", error, report.first_kind, report.first)
	testing.expect_value(t, sink.message_count, 0)
}

@(test)
retained_procedure_body_checks_using_parameters :: proc(t: ^testing.T) {
	Feature_Policy :: enum {Enabled, Positive_First, Negative_First, Negated_In_Tag, Negated}
	for example in ([?]struct {source: string, expected: semantic.Error, policy: Feature_Policy}{
		{"f :: proc(using s: $T) {_ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {a: T = {x}; _ = a}", .None, .Enabled},
		{"f :: proc(using s: $T) {a: T = {x = x}; _ = a}", .None, .Enabled},
		{"f :: proc(s: $T) {a: T = {s.x}; _ = a}", .None, .Enabled},
		{"f :: proc(using s: $T) {a: T = {1}; _ = a; _ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {a: T = {1}; a.x = 2; _ = a; _ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {@(static) a: T = {1}; a.x = 2; _ = a; _ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {@(static) a: T = {x}; _ = a}", .Uncovered_Construct, .Enabled},
		{"f :: proc(using s: $T) {@(static, rodata) a: T = {1}; a = {2}; _ = a; _ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {a: T = {1}; x = 1; _ = a}", .None, .Enabled},
		{"f :: proc(using s: $T) {a: T = {1}; x := 1; _ = a; _ = x}", .Uncovered_Construct, .Enabled},
		{"f :: proc(using s: $T) {a: T = {1}; a.x = 2; _ = a; _ = x}", .None, .Positive_First},
		{"f :: proc(using s: ($T)) {a: (T) = ({(1)}); (a).x = (2); _ = (a); _ = (x)}", .None, .Negative_First},
		{"f :: proc(using s: $T) {a: T = {1}; _ = a; _ = x}", .Uncovered_Construct, .Negated_In_Tag},
		{"f :: proc(using s: ($T)) {a: (T) = ({(1)}); _ = (a); _ = (x)}", .Uncovered_Construct, .Negated},
		{"f :: proc(using s: $T) {a: T = s; _ = a; _ = x}", .None, .Enabled},
		{"f :: proc(using s: ^$T) {x = 1}", .None, .Enabled},
		{"f :: proc(using s: $T) {{x := 1; _ = x}; _ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {{using s; _ = x}; _ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {x :: 1; _ = x}", .None, .Enabled},
		{"f :: proc(using s: $T) {x = 1}", .None, .Enabled},
		{"f :: proc(using s: $T) {x = \"text\"}", .Uncovered_Construct, .Enabled},
		{"f :: proc(using s: $T) {x = missing_name}", .Uncovered_Construct, .Enabled},
		{"f :: proc(using s: $T) {x := 1; _ = x}", .Uncovered_Construct, .Enabled},
		{"f :: proc(using s: $T) {using s; _ = x}", .Uncovered_Construct, .Enabled},
		{"f :: proc(using s: $T) {x :: 1 == 1; when x {_ = 1}}", .None, .Enabled},
		{"f :: proc(using s: $T, x: T) {_ = x}", .None, .Enabled},
		{"f :: proc(using a: $T, using b: T) {_ = x}", .None, .Enabled},
		{"f :: proc(using s: $T, x: $T) {_ = x}", .Uncovered_Construct, .Enabled},
		{"f :: proc(using s: ^$T) {}", .None, .Enabled},
		{"f :: proc(using s: struct {}) {}", .None, .Enabled},
	}) {
		feature_tags := "#+feature using-stmt\n"
		#partial switch example.policy {
		case .Positive_First: feature_tags = "#+feature using-stmt\n#+feature !using-stmt\n"
		case .Negative_First: feature_tags = "#+feature !using-stmt\n#+feature using-stmt\n"
		case .Negated_In_Tag: feature_tags = "#+feature using-stmt !using-stmt\n"
		case .Negated: feature_tags = "#+feature !using-stmt\n"
		}
		using_enabled := example.policy != .Negated_In_Tag && example.policy != .Negated
		prefix, suffix := "package p\n", "\nrecord_provider :: proc(s: struct {x: int}) {}\nusing_provider :: proc(using s: struct {x: int}) {}\n"
		storage := make([]u8, len(feature_tags) + len(prefix) + len(example.source) + len(suffix))
		defer delete(storage)
		offset := copy(storage, feature_tags)
		offset += copy(storage[offset:], prefix)
		offset += copy(storage[offset:], example.source)
		copy(storage[offset:], suffix)
		bundle := check_text("input.odin", string(storage), context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		procedure := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, procedure != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		declarations: [3]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 3) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
		files[0].text_reader = {user_data = &bundle, decode = graph_decode_text_literal}
		messages: [4]diagnostic.Message
		notes: [4]string
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}
		report: semantic.Uncovered_Report
		signature, _, _, resolve_error := semantic.retained_prepare_entity_procedure(input, declarations[1].symbol, &report)
		if !testing.expect_value(t, resolve_error, semantic.Error.None) {return}
		using_signature, _, _, using_signature_error := semantic.retained_prepare_entity_procedure(input, declarations[2].symbol, &report)
		if using_enabled {
			if !testing.expect_value(t, using_signature_error, semantic.Error.None) {return}
			equal, equal_error := semantic.types_equal(artifact, signature, using_signature)
			if !testing.expect_value(t, equal_error, semantic.Error.None) || !testing.expect(t, equal) {return}
		} else if !testing.expect_value(t, using_signature_error, semantic.Error.Uncovered_Construct) {return}
		info, info_error := semantic.type_info(artifact, signature)
		if !testing.expect_value(t, info_error, semantic.Error.None) {return}
		parameter, lookup_error := semantic.lookup_name(artifact, info.params, "s")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		record, type_error := semantic.symbol_type(artifact, parameter)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		bindings := [?]semantic.Retained_Polymorphic_Binding{{name = "T", value = {mode = .Type, type = record}}}
		if example.source != "f :: proc(using s: struct {}) {}" {input.polymorphic_bindings = bindings[:]}
		got := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, got == example.expected, "%q: got %v, wanted %v (first %v at %v)",
		                example.source, got, example.expected, report.first_kind, report.first)
		if example.source == "f :: proc(using s: $T, x: T) {_ = x}" ||
		   example.source == "f :: proc(using a: $T, using b: T) {_ = x}" {
			if testing.expect_value(t, sink.message_count, 1) {
				expected_message := "Namespace collision while 'using' procedure argument 's' of: x"
				if example.source == "f :: proc(using a: $T, using b: T) {_ = x}" {
					expected_message = "Namespace collision while 'using' procedure argument 'b' of: x"
				}
				testing.expect_value(t, messages[0].message, expected_message)
				testing.expect_value(t, messages[0].primary.end - messages[0].primary.start, u64(0))
				if testing.expect_value(t, len(messages[0].notes), 1) {
					testing.expect_value(t, messages[0].notes[0], "x != x")
				}
			}
		} else if example.source == "f :: proc(using s: $T) {x = 1}" ||
		          example.source == "f :: proc(using s: $T) {a: T = {1}; x = 1; _ = a}" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Cannot assign to 'x'")
				testing.expect_value(t, messages[0].primary.end - messages[0].primary.start, u64(1))
				testing.expect_value(t, len(messages[0].notes), 0)
			}
		} else if example.source == "f :: proc(using s: $T) {@(static, rodata) a: T = {1}; a = {2}; _ = a; _ = x}" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Assignment to variable 'a' marked as @(rodata) is not allowed")
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[0].primary.end - messages[0].primary.start, u64(1))
			}
		} else if example.source == "f :: proc(using s: $T) {x = missing_name}" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Undeclared name: missing_name")
			}
		} else {
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}

@(test)
retained_procedure_body_checks_enabled_using :: proc(t: ^testing.T) {
	for example in ([?]struct {body: string, pointer: bool, expected: semantic.Error}{
		{"using s; _ = x", false, .None},
		{"using (s); _ = (x)", false, .None},
		{"when 1 == 1 {using s}; _ = x", false, .None},
		{"using s; {x := 1; _ = x}; _ = x", false, .None},
		{"using s; when true {_ = x}", false, .None},
		{"using (s); when (true) {_ = (x)}", false, .None},
		{"using s; x = 1", true, .None},
		{"x :: 1 == 1; {defer {using s; _ = x}; when x {_ = 1}}", false, .None},
		{"x :: 1 == 1; {defer using s; when x {_ = 1}}", false, .None},
		{"using s; x = 1", false, .None},
		{"_ = x; using s", false, .None},
		{"x := 1; using s; _ = x", false, .Uncovered_Construct},
		{"using s; using s; _ = x", false, .Uncovered_Construct},
	}) {
		prefix, suffix := "#+feature using-stmt\npackage p\nf :: proc(s: $T) {", "}\nrecord_provider :: proc(s: struct {x: int}) {}\n"
		storage := make([]u8, len(prefix) + len(example.body) + len(suffix))
		defer delete(storage)
		offset := copy(storage, prefix)
		offset += copy(storage[offset:], example.body)
		copy(storage[offset:], suffix)
		text := string(storage)
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		procedure := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, procedure != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		declarations: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
		files[0].text_reader = {user_data = &bundle, decode = graph_decode_text_literal}
		messages: [4]diagnostic.Message
		notes: [4]string
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}
		report: semantic.Uncovered_Report
		signature, _, _, resolve_error := semantic.retained_prepare_entity_procedure(input, declarations[1].symbol, &report)
		if !testing.expectf(t, resolve_error == .None, "record: %v, first %v at %v", resolve_error, report.first_kind, report.first) {return}
		info, info_error := semantic.type_info(artifact, signature)
		if !testing.expect_value(t, info_error, semantic.Error.None) {return}
		parameter, lookup_error := semantic.lookup_name(artifact, info.params, "s")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		record, type_error := semantic.symbol_type(artifact, parameter)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		if example.pointer {
			record, type_error = semantic.artifact_pointer(artifact, record)
			if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		}
		bindings := [?]semantic.Retained_Polymorphic_Binding{{name = "T", value = {mode = .Type, type = record}}}
		input.polymorphic_bindings = bindings[:]
		got := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, got == example.expected, "%q: got %v, wanted %v (first %v at %v)",
		                example.body, got, example.expected, report.first_kind, report.first)
		if example.body == "using s; x = 1" && !example.pointer {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Cannot assign to 'x' which is from a 'using' procedure parameter")
				testing.expect_value(t, messages[0].primary.end - messages[0].primary.start, u64(0))
				if testing.expect_value(t, len(messages[0].notes), 1) {
					testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Did you mean to pass 'x' by pointer?")
				}
			}
		} else if example.body == "x :: 1 == 1; {defer using s; when x {_ = 1}}" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Non-constant boolean 'when' condition")
			}
		} else if example.body == "_ = x; using s" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Undeclared name: x")
			}
		} else {
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}

@(test)
retained_procedure_body_dispatches_general_statements :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, count: int, error: semantic.Error}{
		{"package p\n\nmain :: proc() {\n\tfor {\n\t\tif true {break lost}\n\t\t(1 == 1) or_continue gone\n\t\t(1 == 1) or_break absent\n\t}\n}\n", "Undeclared name: lost", 3, .None},
		{"package p\nmain :: proc() {for {continue lost}}\n", "Undeclared name: lost", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {for {break lost}}}\n", "Undeclared name: lost", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {for {(1 == 1) or_break lost}}}\n", "Undeclared name: lost", 2, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {for {switch {case: (1 == 1) or_break lost}}}}\n", "Undeclared name: lost", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: for {for {(1 == 1) or_break lost}}}}\n", "Undeclared name: lost", 2, .None},
		{"package p\nmain :: proc() {for {defer (1 == 1) or_break lost}}\n", "A labelled 'or_break' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {for {defer (1 == 1) or_break lost}}}\n", "A labelled 'or_break' cannot be used within a 'defer'", 2, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {for {(1 == 1) or_break _}}}\n", "'_' cannot be used as a value", 2, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {for {n := 2; (1 == 1) or_break n}}}\n", "'n' is not a label", 2, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {for {defer (1 == 1) or_continue lost}}}\n", "A labelled 'or_continue' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: for {for {(1 == 1) or_break}}}}\n", "Missing return statement at the end of the procedure", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {_: for {for {(1 == 1) or_break}}}}\n", "A label's name cannot be a blank identifier", 2, .None},
		{"package p\n\nmain :: proc() {\n\t_ = value\n\tvalue := 1\n\t_ = value\n}\n", "Undeclared name: value", 1, .None},
		{"package p\n\nmain :: proc() {\n\tx := 1\n\t{x := x + 1; _ = x}\n\t{x := true; _ = x}\n\t_ = x + 1\n}\n", "", 0, .None},
		{"package p\nmain :: proc() {x := 7; {x := x; _ = x; {_ = limit; limit :: 3; _ = limit}}; when true {chosen := x}; _ = chosen; for i in 0..<2 {inner: for {_ = i; break inner}; _ = i}}\n", "", 0, .None},
		{"package p\nmain :: proc() {x := (7); {x := ((x)); _ = (x); {_ = (limit); limit :: (3); _ = (limit)}}; when (true) {chosen := (x)}; _ = (chosen); for i in ((0)..<(2)) {inner: for {_ = (i); break inner}; _ = (i)}}\n", "", 0, .None},
		{"package p\n\nmain :: proc() {\n\twhen true {value := 1}\n\t_ = value\n}\n", "", 0, .None},
		{"package p\n\nmain :: proc() {\n\t_ = value\n\twhen true {value := 1}\n\t_ = value\n}\n", "Undeclared name: value", 1, .None},
		{"package p\nmain :: proc() {value := 1; when true {_ = value}}\n", "", 0, .None},
		{"package p\nmain :: proc() {flag :: true; {flag := false; when flag {_ = 1}; _ = flag}}\n", "Non-constant boolean 'when' condition", 1, .None},
		{"package p\nmain :: proc() {flag :: (true); {flag := (false); when (flag) {_ = (1)}; _ = (flag)}}\n", "Non-constant boolean 'when' condition", 1, .None},
		{"package p\nmain :: proc() {true := false; when true {_ = 1}; _ = true}\n", "Non-constant boolean 'when' condition", 1, .None},
		{"package p\nmain :: proc() {flag := true; when true {when flag {_ = 1}}; _ = flag}\n", "Undeclared name: flag", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {when true {flag := true}; when flag {_ = 1}; _ = flag}\n", "Undeclared name: flag", 1, .Uncovered_Construct},
		{"package p\n\nmain :: proc() {\n\touter := 1\n\t_ = proc() {_ = outer}\n\tinner :: proc() {_ = outer}\n\t_ = inner\n\t_ = outer\n}\n", "Undeclared name: outer", 2, .None},
		{"package p\nmain :: proc() {outer := 1; g :: proc() {_ = outer}; _ = g; _ = outer}\n", "Undeclared name: outer", 1, .None},
		{"package p\n\nmain :: proc() {\n\tif true {unused := 1}\n}\n", "'unused' declared but not used", 1, .None},
		{"package p\nmain :: proc() {if true {unused :: 1}}\n", "'unused' declared but not used", 1, .None},
		{"package p\nmain :: proc() {if true {a, b := 1, 2}}\n", "'a' declared but not used", 2, .None},
		{"package p\nmain :: proc() {if true {{x := 1}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = value; value :: 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = value; when true {value :: 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {a, b := 1, 2; _, _ = a, b}\n", "", 0, .None},
		{"package p\nmain :: proc() {a, _ := 1, 2; _ = a}\n", "", 0, .None},
		{"package p\nmain :: proc() {a, b := 1, 2; c, _ := a, b; _, _, _ = a, b, c}\n", "", 0, .None},
		{"package p\nmain :: proc() {a, a := 1, 2; _ = a}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {a, b := 1, a; _, _ = a, b}\n", "Undeclared name: a", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {switch 1 {case: case: case:}}\n", "multiple default clauses", 2, .None},
		{"package p\nmain :: proc() {switch 1 {case ((1)): case (1): case +1:}}\n", "Duplicate case '1'", 2, .None},
		{"package p\nmain :: proc() {fallthrough}\n", "'fallthrough' statement in illegal position, expected at the end of a 'case' block", 1, .None},
		{"package p\nmain :: proc() {switch 1 {case: fallthrough; _ = 1}}\n", "'fallthrough' statement in illegal position, expected at the end of a 'case' block", 1, .None},
		{"package p\nmain :: proc() {switch 1 {case: if 1 == 1 {fallthrough}}}\n", "'fallthrough' statement in illegal position, expected at the end of a 'case' block", 1, .None},
		{"package p\nmain :: proc() {switch 1 {case: fallthrough}}\n", "", 0, .None},
		{"package p\nmain :: proc() {switch 1 {case 1: {fallthrough}; case: _ = 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {switch 1 {case 1: fallthrough; ; case: _ = 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {switch 1 {case 1: fallthrough; case: return proc(){}}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {switch 1 {case 1: {fallthrough}; case: fallthrough}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {switch 1 {case 1: fallthrough; case: _ = 1}}}\n", "Missing return statement at the end of the procedure", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {fallthrough}}\n", "'fallthrough' statement in illegal position, expected at the end of a 'case' block", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {fallthrough; _ = 1}}\n", "'fallthrough' statement in illegal position, expected at the end of a 'case' block", 2, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {switch 1 {case 1: if 1 == 1 {fallthrough}; case: return proc(){}}}}\n", "'fallthrough' statement in illegal position, expected at the end of a 'case' block", 2, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) {switch v in x {case proc(): _ = v; case proc() -> proc(): _ = v}}}\n", "", 0, .None},
		{"package p\n\nmain :: proc() {\n\t_ = proc(x: union {proc(), proc() -> proc()}) {\n\t\tswitch v in x {\n\t\tcase proc(): fallthrough\n\t\tcase proc() -> proc(): _ = v\n\t\t}\n\t}\n\t_ = proc(x: union {proc(), proc() -> proc()}) -> proc() {\n\t\tswitch v in x {\n\t\tcase proc(): fallthrough\n\t\tcase proc() -> proc(): _ = v; return proc() {}\n\t\t}\n\t}\n}\n", "'fallthrough' statement not allowed within a type switch statement", 3, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) {switch v in x {case proc(): fallthrough; case proc() -> proc(): _ = v}}}\n", "'fallthrough' statement not allowed within a type switch statement", 1, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) {switch v in x {case proc(): for {fallthrough}; _ = v; case proc() -> proc(): _ = v}}}\n", "'fallthrough' statement not allowed within a type switch statement", 1, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) {switch v in x {case proc(): defer fallthrough; _ = v; case proc() -> proc(): _ = v}}}\n", "'fallthrough' statement in illegal position, expected at the end of a 'case' block", 1, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) {switch v in x {case proc(): switch 1 {case: fallthrough}; _ = v; case proc() -> proc(): _ = v}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) -> proc() {switch v in x {case proc(): fallthrough; case proc() -> proc(): _ = v; return proc(){}}}}\n", "'fallthrough' statement not allowed within a type switch statement", 2, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) -> proc() {#partial switch v in x {case proc(): _ = v; return proc(){}; case: _ = v; return proc(){}}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc(x: union {proc(), proc() -> proc()}) {#partial switch v in x {case proc(): _ = v}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {return 1, 2}\n", "No return values expected", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {return 1, 2}}\n", "Expected 1 return values, got 2", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> (x: proc(), y: proc()) {return 1, 2, 3}}\n", "Expected 2 return values, got 3", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> (x: proc(), y: proc(), z: proc()) {return 1, 2}}\n", "Expected 3 return values, got 2", 1, .None},
		{"package p\nf :: proc(x: $T) -> (T, T) {_ = x; return 1}\n", "Expected 2 return values, got 1 (untyped integer)", 1, .None},
		{"package p\nf :: proc(x: $T) -> (a: T, b: T) {return x}\n", "Expected 2 return values, got 1 (int)", 1, .None},
		{"package p\nf :: proc(x: $T) -> (a: T, b: T) {_ = x; return}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T) -> (a: T, b: T) {v := x == x; w := x == x; return v, w}\n", "Cannot assign value 'v' of type 'bool' to 'int' in return statement", 2, .None},
		{"package p\nf :: proc(x: $T) -> (T, T) {v := x == x; return x, v}\n", "Cannot assign value 'v' of type 'bool' to 'int' in return statement", 1, .None},
		{"package p\nf :: proc(x: $T) -> (T, T) {_ = x; return}\n", "Expected 2 return values, got 0", 1, .None},
		{"package p\nf :: proc(x: $T) -> (a: T, b: T) {v := x == x; return v, x, x}\n", "Expected 2 return values, got 3", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {return 1, missing}}\n", "Undeclared name: missing", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {#reverse for value, index in \"abc\" {_, _ = value, index}}\n", "", 0, .None},
		{"package p\nmain :: proc() {condition :: 1 == 1; #reverse for value in \"a\" {_ = value}; when condition {_ = 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#reverse for value in \"a\" {_ = value; break}}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T) -> T {#reverse for value in \"a\" {_, _ = value, x}}\n", "Missing return statement at the end of the procedure 'f'", 1, .None},
		{"package p\nf :: proc(x: $T) -> T {#partial switch x {case: return x}}\n", "#partial switch statement can be only used with an enum type", 1, .None},
		{"package p\nmain :: proc() {#unroll for i in 0..<3 {_ = i}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll(2) for v, i in ((-2)..=(2)) {_, _ = (v), (i)}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for in 0..<4 {}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for _ in (2..<3) do _ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for i in 0..<3 {return}; _ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for i in 0..<2 {#unroll for j in 0..<511 {_, _ = i, j}; #unroll for j in 0..<3 {_ = j}}; #unroll for k in 0..<1023 {_ = k}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for i in ((0)..<(2)) {#unroll for j in ((0)..<(511)) {_, _ = (i), (j)}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for i in 0..<2 {#unroll for j in 0..<512 {_, _ = i, j}}}\n", "Nested '#unroll for' loop cannot be inlined as it exceeds the maximum '#unroll for' depth (512 levels >= 1024 maximum levels)", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {#unroll for i in ((0)..<(2)) {#unroll for j in ((0)..<(512)) {_, _ = (i), (j)}}}\n", "Nested '#unroll for' loop cannot be inlined as it exceeds the maximum '#unroll for' depth (512 levels >= 1024 maximum levels)", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {#unroll for i, i in 0..<1024 {_ = i}}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {#unroll for value, index in \"aé\" {_, _ = value, index}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for value, index in ((\"é\")) {_, _ = (value), (index)}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#unroll for i in 0..<512 {#unroll for value in \"é\" {_, _ = i, value}}}\n", "Nested '#unroll for' loop cannot be inlined as it exceeds the maximum '#unroll for' depth (2 levels >= 1024 maximum levels)", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {if (1 == 1) {_ = 1} else {_ = 2}}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T) -> T {y := x == x; return y}\n", "Cannot assign value 'y' of type 'bool' to 'int' in return statement", 1, .None},
		{"package p\nf :: proc(x: ($T)) -> (T) {y := x == x; return (y)}\n", "Cannot assign value '(y)' of type 'bool' to 'int' in return statement", 1, .None},
		{"package p\nf :: proc(x: $T) -> T {return x}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T) -> T where T == int {return x}\n", "", 0, .None},
		{"package p\nf :: (proc(x: ($T)) -> (T) where (T == int) {return (x)})\n", "", 0, .None},
		{"package p\nf :: proc(x: $T) where T == int {_ = x}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T) -> T {T :: 3; _ = T; return x}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T) -> $T {return x}\n", "", 0, .Uncovered_Construct},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {a, b := pair(); _ = a; _ = b; _ = x}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {_, b := pair(); _ = b; _ = x}\n", "", 0, .None},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {a, b, c := pair(); _, _, _ = a, b, c; _ = x}\n", "", 0, .Uncovered_Construct},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {a, a := pair(); _ = a; _ = x}\n", "", 0, .Uncovered_Construct},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {_, _ := pair(); _ = x}\n", "No new declarations on the left hand side", 1, .None},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (a: T) {a, b := pair(); _ = b; return x}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {if 1 == 1 do _ = 1; else do _ = 2}\n", "", 0, .None},
		{"package p\nmain :: proc() {if (1 == 1) do _ = 1; else do _ = 2}\n", "", 0, .None},
		{"package p\nmain :: proc() {if 1 == 1 do x := 1}\n", "'x' declared but not used", 1, .None},
		{"package p\nmain :: proc() {if 1 == 1 {x := 1}}\n", "'x' declared but not used", 1, .None},
		{"package p\nmain :: proc() {if (1 == 1) {x := 1; _ = 2}}\n", "", 0, .None},
		{"package p\nmain :: proc() {x := 1; {if x {}; x :: true}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {x := 1; {if (x) {}; x :: true}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {x := 1; {if x {}; when true {x :: true}}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 1 {_ = 1} else {_ = 2}}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 2 {_ = 1} else when 1 == 1 {_ = 2} else {_ = 3}}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 1 {x := 1}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 2 {x := 1} else {x := 2}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 1 {when 1 == 1 {x := 1}}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 2 {x := 1}; _ = x}\n", "Undeclared name: x", 1, .None},
		{"package p\nmain :: proc() {x := 2; when 1 == 1 {x := 1}; _ = x}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {when 1 == 1 {_ = 1} else {x :: 2}; _ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = x; when 1 == 1 {x :: 2} else {bad :: missing}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = (x); when (1 == 1) {x :: (2)} else {bad :: (missing)}}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 1 {x :: 2; when x == 2 {y :: 3}}; _ = y}\n", "", 0, .None},
		{"package p\nmain :: proc() {when condition {x :: 2}; condition :: 1 == 1; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {when condition {x :: 2}; when 1 == 1 {condition :: 1 == 1}; _ = x}\n", "Undeclared name: condition", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {when 1 == 1 {return; x :: 2}}\n", "", 0, .None},
		{"package p\nmain :: proc() {#bounds_check when 1 == 1 {_ = 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = x; #bounds_check when 1 == 1 {x :: 2}}\n", "", 0, .None},
		{"package p\nmain :: proc() {condition :: 1 == 1; #unroll for i in 0..<2 {_ = i}; when condition {_ = 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {when 1 == 1 {return; _ = 1}}\n", "Statements after this 'return' are never executed", 1, .None},
		{"package p\nmain :: proc() {return; when 1 == 1 {_ = 1}}\n", "Statements after this 'return' are never executed", 1, .None},
		{"package p\nmain :: proc() {using 1}\n", "'using' has been disallowed as it is considered bad practice to use as a statement outside of immediate refactoring", 1, .None},
		{"package p\nmain :: proc() {defer using 1}\n", "'using' has been disallowed as it is considered bad practice to use as a statement outside of immediate refactoring", 1, .None},
		{"package p\nmain :: proc() {using missing}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; {if x {}; x :: (1 == 1)}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {x := 1; {if (x) {}; x :: (1 == 1)}; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {return; c :: 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {a :: b; b :: 1; _ = (a)}\n", "", 0, .None},
		{"package p\nmain :: proc() {a, b :: 1, 2; _ = a; _ = b}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc() {_ = 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = (proc() {})}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc() {_ = proc() {}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {c :: 1; _ = proc() {_ = c}}\n", "", 0, .None},
		{"package p\nmain :: proc() {c :: 1; _ = proc() {_ = proc() {_ = c}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc() {_ = 1}; _ = g}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: (proc() {}); _ = g}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = g; g :: proc() {}}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc() {_ = c}; c :: 1; _ = g}\n", "", 0, .None},
		{"package p\nmain :: proc() {g := proc() {_ = 1}; _ = g}\n", "", 0, .None},
		{"package p\nmain :: proc() {g := (proc() {}); _ = g}\n", "", 0, .None},
		{"package p\nmain :: proc() {g := proc \"contextless\" () {_ = 1}; g()}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" () {}; g()}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" () {g()}; _ = g}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" () {h()}; h :: proc \"contextless\" () {g()}; _, _ = g, h}\n", "", 0, .None},
		{"package p\nmain :: proc() {@(static) x := 1; x += 2; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {@(thread_local) x: int; x += 1; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {a, b: int; a, b = 1, 2; _, _ = a, b}\n", "", 0, .None},
		{"package p\nmain :: proc() {@(static) a, b := 1, 2; @(thread_local) c, d: int; a, c = b, d; _, _ = a, c}\n", "", 0, .None},
		{"package p\nmain :: proc() {@(static) a, b: u8 = 1, 2; _, _ = a, b}\n", "", 0, .None},
		{"package p\nmain :: proc() {@(static, rodata) a, b := 1, 2; a, b = 3, 4}\n", "Assignment to variable 'a' marked as @(rodata) is not allowed", 2, .None},
		{"package p\nf :: proc(v: int) {@(static) a, b := 1, v; _, _ = a, b}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(v: int) {@(static) a, _ := 1, v; _ = a}\n", "The 'static' attribute is not allowed to be applied to '_'", 1, .None},
		{"package p\nmain :: proc() {@(thread_local) a, _ := 1, 2; _ = a}\n", "The 'thread_local' attribute is not allowed to be applied to '_'", 1, .None},
		{"package p\nmain :: proc() {@(rodata) a, _ := 1, 2; _ = a}\n", "Only global or @(static) variables can have @(rodata) applied", 2, .None},
		{"package p\nmain :: proc() {pair :: proc \"contextless\" () -> (int, int) {return 1, 2}; @(static) a, b := pair(); _, _ = a, b}\n", "A static variable declaration with a default value must be constant", 2, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" () -> int {return x}; @(static) x := 1; _ = g()}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" () -> int {return x}; @(thread_local = \"localexec\") x := 1; _ = g()}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" () -> int {return x}; x := 1; _ = x; _ = g()}\n", "Undeclared name: x", 1, .None},
		{"package p\nmain :: proc() {@(static, rodata) x := 1; x = 2}\n", "Assignment to variable 'x' marked as @(rodata) is not allowed", 1, .None},
		{"package p\nmain :: proc() {@(static, rodata) x := 1; (x) = 2}\n", "Assignment to variable 'x' marked as @(rodata) is not allowed", 1, .None},
		{"package p\nmain :: proc() {@(static, rodata) x := 1; x += 2}\n", "Assignment to variable 'x' marked as @(rodata) is not allowed", 1, .None},
		{"package p\nmain :: proc() {@(rodata) x := 1; _ = x}\n", "Only global or @(static) variables can have @(rodata) applied", 1, .None},
		{"package p\nmain :: proc() {@(static = true) x := 1; _ = x}\n", "'static' does not have any parameters", 1, .None},
		{"package p\nmain :: proc() {@(thread_local = \"invalid\") x: int; _ = x}\n", "Invalid thread local model 'invalid'. Valid models:", 1, .None},
		{"package p\nmain :: proc() {@(thread_local = \"bad\\x00tail\") x: int; _ = x}\n", "Invalid thread local model 'bad'. Valid models:", 1, .None},
		{"package p\nmain :: proc() {@(static, thread_local) x: int; _ = x}\n", "The 'static' attribute is not needed if 'thread_local' is applied", 1, .None},
		{"package p\nf :: proc(v: int) {@(static) x := v; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nmain :: proc() {get :: proc \"contextless\" () -> int {return 1}; @(static) x := get(); _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(v: int) {@(static) x := (v + 1) * 2; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(a: []u8) {@(static) x := string(a); _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(a: []u8) {@(static) x := ((string)((a))); _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(a: []u8) {@(static) x := cast(string)a; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(a: []u8) {@(static) x := (cast((string))(a)); _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(p: ^int, r: rawptr) {@(static) x := p == r; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(p: ^int, r: rawptr) {@(static) x := ((p) == (r)); _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(v: bool) {@(thread_local) x := false && v; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(s: struct {value: int}) {@(static) x := s.value; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nmain :: proc() {@(static) x := (1 + 2) * 3; _ = x}\n", "", 0, .None},
		{"package p\nf :: proc(v: int) {@(static) x := -v; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nmain :: proc() {v := 1; @(static) p := &v; _, _ = p, v}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(v: int) {@(thread_local) x := cast(u32)v; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(v: int) {@(static) x: u32 = auto_cast v; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nmain :: proc() {@(static) x := -1; @(thread_local) y := cast(u32)1; _, _ = x, y}\n", "", 0, .None},
		{"package p\nf :: proc(v: int) {@(static) x := 1 if true else v; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nmain :: proc() {@(static) x := 1 if true else 2; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(v: int) {@(thread_local) x := v when true else 1; _ = x}\n", "A static variable declaration with a default value must be constant", 1, .None},
		{"package p\nf :: proc(v: int) {@(static) x := 1 when true else v; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {@(static, rodata) x: [2]int = {1, 2}; x[0] = 2}\n", "Assignment to variable 'x' marked as @(rodata) is not allowed", 1, .None},
		{"package p\nmain :: proc() {@(static, rodata) x: [2]int = {1, 2}; (x)[0] = 2}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" (f: proc \"contextless\" ()) {_ = f}; g(proc \"contextless\" () {})}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc \"contextless\" (f: proc \"contextless\" ()) {_ = f}; g(proc \"contextless\" () {return; _ = 1})}\n", "Statements after this 'return' are never executed", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; g :: proc \"contextless\" (f: proc \"contextless\" ()) {_ = f}; g(proc \"contextless\" () {_ = x}); _ = x}\n", "Undeclared name: x", 1, .Uncovered_Construct},
		{"package p\nmain :: proc() {g := proc() {return; _ = 1}; _ = g}\n", "Statements after this 'return' are never executed", 1, .None},
		{"package p\nmain :: proc() {x := 1; g := proc() {_ = x}; _ = g; _ = x}\n", "Undeclared name: x", 1, .None},
		{"package p\nmain :: proc() {return; g :: proc() {}}\n", "", 0, .None},
		{"package p\nmain :: proc() {g :: proc() {g()}; _ = g}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; _ = proc() {_ = x}; _ = x}\n", "Undeclared name: x", 1, .None},
		{"package p\nmain :: proc() {x := 1; c :: x; _ = c; _ = x}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := (1 == 1); {if x {}; x :: 3}; _ = x}\n", "Non-boolean condition in 'if' statement", 1, .None},
		{"package p\nmain :: proc() {switch {case: _ = 1}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for ;; {break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for _ = 0; 1 == 1; _ = 1 {break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for _ = 0; (1 == 1); _ = 1 {break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for _ = 0; true; _ = 1 {break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for _ = 0; ; _ = 1 {break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for i := 0; i < 1; i += 1 {}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for ; 1; _ = 1 {break}}\n", "Non-boolean condition in 'for' statement", 1, .None},
		{"package p\nmain :: proc() {for ; (1); _ = 1 {break}}\n", "Non-boolean condition in 'for' statement", 1, .None},
		{"package p\nmain :: proc() {for {break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for c, i in \"hé\" {_ = c; _ = i}}\n", "", 0, .None},
		{"package p\nmain :: proc() {s := \"hello\"; for c in s {_ = c}}\n", "", 0, .None},
		{"package p\nmain :: proc() {n := 4; for value, index in 0..<n {_, _ = value, index}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for value, index in 0..<4 do _, _ = value, index}\n", "", 0, .None},
		{"package p\nmain :: proc() {n := 2; for n = 1; value in 0..<n {_, _ = n, value}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for _ = 1; value in \"ab\" do _ = value}\n", "", 0, .None},
		{"package p\nmain :: proc() {#reverse for value in \"ab\" do _ = value}\n", "", 0, .None},
		{"package p\nmain :: proc() {for value in 0..<4 do break; _ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc(s: []proc()) {for v, i in s {_ = v; _ = i}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc(s: [dynamic]proc()) {for v in s {_ = v}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = proc(s: [dynamic; 4]proc()) {for v, i in s {_ = v; _ = i}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for c in \"a\" {c = 1}}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {outer: for {break outer}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: for {for {break outer}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: for {for {continue outer}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: {break outer}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: if 1 == 1 {break outer}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: switch {case: break outer}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: for {break outer; _ = 1}}\n", "Statements after this 'break' are never executed", 1, .None},
		{"package p\nmain :: proc() {outer: for {}; outer: for {}}\n", "Duplicate label with the name 'outer'", 1, .None},
		{"package p\nmain :: proc() {outer: for {}; {outer: for {break outer}}}\n", "Duplicate label with the name 'outer'", 1, .None},
		{"package p\nmain :: proc() {_ = proc() {outer: for {}}; outer: for {}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: for {_ = outer}}\n", "'outer' is a label and cannot be used as an expression", 1, .None},
		{"package p\nmain :: proc() {outer: {if outer {}}}\n", "'outer' is a label and cannot be used as an expression", 1, .None},
		{"package p\nmain :: proc() {outer: for {break}; _ = outer}\n", "Undeclared name: outer", 1, .None},
		{"package p\nmain :: proc() {x := 1; break x}\n", "'x' is not a label", 1, .None},
		{"package p\nmain :: proc() {x := 1; break x; _ = x}\n", "Statements after this 'break' are never executed", 2, .None},
		{"package p\nmain :: proc() {x := 1; defer break x}\n", "'x' is not a label", 1, .None},
		{"package p\nmain :: proc() {outer: switch {case: continue outer}}\n", "Label 'outer' can only be used with 'break'", 1, .None},
		{"package p\nmain :: proc() {outer: {continue outer; _ = 1}}\n", "Statements after this 'continue' are never executed", 2, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: {for {continue outer}}}}\n", "Label 'outer' can only be used with 'break'", 1, .None},
		{"package p\nmain :: proc() {break _}\n", "'_' cannot be used as a value", 1, .None},
		{"package p\nmain :: proc() {_: for {break _}}\n", "A label's name cannot be a blank identifier", 2, .None},
		{"package p\nmain :: proc() {_: for {break}; _: for {break}}\n", "A label's name cannot be a blank identifier", 2, .None},
		{"package p\nmain :: proc() {outer: for {defer break outer}}\n", "A labelled 'break' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {outer: for {defer continue outer}}\n", "A labelled 'continue' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {outer: for {defer {break outer; _ = 1}}}\n", "Statements after this 'break' are never executed", 2, .None},
		{"package p\nmain :: proc() {defer {outer: for {break outer}}}\n", "A labelled 'break' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: for {defer break outer}}}\n", "A labelled 'break' cannot be used within a 'defer'", 2, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: for {defer continue outer}}}\n", "A labelled 'continue' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: for {for {break outer}}}}\n", "Missing return statement at the end of the procedure", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: {for {break outer}}}}\n", "Missing return statement at the end of the procedure", 1, .None},
		{"package p\nmain :: proc() {_ = proc() -> proc() {outer: for {for {continue outer}}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for {(1 == 1) or_break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for {((1 == 1) or_break)}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for {((1 == 1) or_continue)}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: for {for {(1 == 1) or_break outer; ((1 == 1) or_continue outer)}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {outer: switch {case: (1 == 1) or_continue outer}}\n", "Label 'outer' can only be used with 'or_break'", 1, .None},
		{"package p\nmain :: proc() {outer: for {defer (1 == 1) or_break outer}}\n", "A labelled 'or_break' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {outer: for {defer ((1 == 1) or_continue outer)}}\n", "A labelled 'or_continue' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {x := 1; (1 == 1) or_break x; _ = x}\n", "'x' is not a label", 1, .None},
		{"package p\nmain :: proc() {for {(1 == 1) or_break _}}\n", "'_' cannot be used as a value", 1, .None},
		{"package p\nmain :: proc() {((1 == 1) or_return)}\n", "'or_return' requires the current procedure to have at least one return value", 1, .None},
		{"package p\nmain :: proc() {for {defer ((1 == 1) or_break)}}\n", "'or_break' cannot be used within a 'defer'", 1, .None},
		{"package p\nmain :: proc() {for do break}\n", "", 0, .None},
		{"package p\nmain :: proc() {for do continue}\n", "", 0, .None},
		{"package p\nmain :: proc() {for do x := 1}\n", "'x' declared but not used", 1, .None},
		{"package p\nmain :: proc() {for 1 == 1 do _ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {for (1 == 1) do _ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {for {continue}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for {switch {case: break}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {for {switch {case: continue}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {defer for {break}}\n", "", 0, .None},
		{"package p\nmain :: proc() {break; _ = 1}\n", "'break' only allowed in non-inline loops or 'switch' statements", 1, .None},
		{"package p\nmain :: proc() {continue}\n", "'continue' only allowed in non-inline loops", 1, .None},
		{"package p\nmain :: proc() {for {defer break}}\n", "'break' only allowed in non-inline loops or 'switch' statements", 1, .None},
		{"package p\nmain :: proc() {for {defer {continue}}}\n", "'continue' only allowed in non-inline loops", 1, .None},
		{"package p\nmain :: proc() {for {break; _ = 1}}\n", "Statements after this 'break' are never executed", 1, .None},
		{"package p\nmain :: proc() {for {continue; _ = 1}}\n", "Statements after this 'continue' are never executed", 1, .None},
		{"package p\nwhen true {shadow :: 2}\nmain :: proc() {shadow := 1; _ = shadow}\n", "", 0, .None},
		{"package p\nmain :: proc() {defer {return missing(); return}}\n", "'return' cannot be used within a defer statement", 2, .None},
		{"package p\nmain :: proc() {return; _ = 1}\n", "Statements after this 'return' are never executed", 1, .None},
		{"package p\nmain :: proc() {#no_bounds_check return; _ = 1}\n", "Statements after this 'return' are never executed", 1, .None},
		{"package p\nmain :: proc() {#type_assert #no_bounds_check return; _ = 1}\n", "Statements after this 'return' are never executed", 1, .None},
		{"package p\nmain :: proc() {#no_bounds_check x := 1; _ = x}\n", "", 0, .None},
		{"package p\nmain :: proc() {#bounds_check {#no_type_assert {_ = 1}}}\n", "", 0, .None},
		{"package p\nmain :: proc() {defer #no_bounds_check x := 1}\n", "You cannot defer a declaration", 1, .None},
		{"package p\nmain :: proc() {defer @(static) x := 1}\n", "You cannot defer a declaration", 1, .None},
		{"package p\nmain :: proc() {defer {@(static) x := 1; _ = x}}\n", "'static' variables cannot be declared within a defer statement", 1, .None},
		{"package p\nmain :: proc() {defer {@(thread_local) x := 1; _ = x}}\n", "'thread_local' variables cannot be declared within a defer statement", 1, .None},
		{"package p\nf :: proc(v: int) {defer {@(static) x := v; _ = x}}\n", "'static' variables cannot be declared within a defer statement", 1, .None},
		{"package p\nf :: proc(v: int) {@(static, thread_local) x := v; _ = x}\n", "The 'static' attribute is not needed if 'thread_local' is applied", 1, .None},
		{"package p\nmain :: proc() {@(static, rodata) _ := 1}\n", "No new declarations on the left hand side", 1, .None},
		{"package p\nmain :: proc() {@(static) _, _ := 1, 2}\n", "No new declarations on the left hand side", 2, .None},
		{"package p\nmain :: proc() {if 1 {_ = 1} else {_ = 2}}\n", "Non-boolean condition in 'if' statement", 1, .None},
		{"package p\nmain :: proc() {missing()}\n", "Undeclared name: missing", 1, .Uncovered_Construct},
		{"package p\nmain :: proc(value: int) {}\n", "", 0, .None},
		{"package p\nmain :: proc() -> int {}\n", "Missing return statement at the end of the procedure 'main'", 1, .None},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expectf(t, bundle.front_parsed != nil, "failed to parse %q", example.text) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		procedure := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, procedure != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
		files[0].text_reader = {user_data = &bundle, decode = graph_decode_text_literal}
		messages: [4]diagnostic.Message
		labels: [4]diagnostic.Label
		notes: [8]string
		text: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}
		bindings: [1]semantic.Retained_Polymorphic_Binding
		if example.text == "package p\nf :: proc(x: $T) -> T {y := x == x; return y}\n" ||
		   example.text == "package p\nf :: proc(x: ($T)) -> (T) {y := x == x; return (y)}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> T {return x}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> T where T == int {return x}\n" ||
		   example.text == "package p\nf :: (proc(x: ($T)) -> (T) where (T == int) {return (x)})\n" ||
		   example.text == "package p\nf :: proc(x: $T) where T == int {_ = x}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> T {T :: 3; _ = T; return x}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> $T {return x}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> (T, T) {_ = x; return 1}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> (a: T, b: T) {return x}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> (a: T, b: T) {_ = x; return}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> (a: T, b: T) {v := x == x; w := x == x; return v, w}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> (T, T) {v := x == x; return x, v}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> (T, T) {_ = x; return}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> (a: T, b: T) {v := x == x; return v, x, x}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> T {#reverse for value in \"a\" {_, _ = value, x}}\n" ||
		   example.text == "package p\nf :: proc(x: $T) -> T {#partial switch x {case: return x}}\n" ||
		   example.text == "package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {a, b := pair(); _ = a; _ = b; _ = x}\n" ||
		   example.text == "package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {_, b := pair(); _ = b; _ = x}\n" ||
		   example.text == "package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {a, b, c := pair(); _, _, _ = a, b, c; _ = x}\n" ||
		   example.text == "package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {a, a := pair(); _ = a; _ = x}\n" ||
		   example.text == "package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {_, _ := pair(); _ = x}\n" ||
		   example.text == "package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (a: T) {a, b := pair(); _ = b; return x}\n" {
			integer_symbol, lookup_error := semantic.lookup_name(artifact, universe, "int")
			if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
			integer_type, type_error := semantic.symbol_type(artifact, integer_symbol)
			if !testing.expect_value(t, type_error, semantic.Error.None) {return}
			bindings[0] = {name = "T", value = {mode = .Type, type = integer_type}}
			input.polymorphic_bindings = bindings[:]
		}
		report: semantic.Uncovered_Report
		got := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v (first %v at %v)", example.text, got, example.error, report.first_kind, report.first)
		if example.text == "package p\nf :: proc(x: $T) -> T {return x}\n" {
			bindings[0].name = "U"
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
			bindings[0].name = "T"
			bindings[0].value.type = 0
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Invalid_Value)
			input.polymorphic_bindings = nil
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
		}
		if testing.expectf(t, sink.message_count == example.count, "%q: got %d diagnostics, wanted %d", example.text, sink.message_count, example.count) && example.count > 0 {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			if example.text == "package p\nmain :: proc() {@(static, rodata) x := 1; x = 2}\n" {
				testing.expect_value(t, messages[0].primary, source.Span{1, 52, 53})
			} else if example.text == "package p\nmain :: proc() {@(static) _, _ := 1, 2}\n" {
				testing.expect_value(t, messages[1].message, "The 'static' attribute is not allowed to be applied to '_'")
			} else if example.text == "package p\nmain :: proc() {@(static, rodata) a, b := 1, 2; a, b = 3, 4}\n" {
				testing.expect_value(t, messages[1].message, "Assignment to variable 'b' marked as @(rodata) is not allowed")
			} else if example.text == "package p\nmain :: proc() {@(static, rodata) x := 1; (x) = 2}\n" {
				testing.expect_value(t, messages[0].primary, source.Span{1, 52, 55})
			} else if example.text == "package p\nmain :: proc() {@(rodata) x := 1; _ = x}\n" {
				testing.expect_value(t, messages[0].primary, source.Span{1, 36, 36})
			} else if example.text == "package p\nf :: proc(v: int) {@(static) x := v; _ = x}\n" {
				testing.expect_value(t, messages[0].primary, source.Span{1, 39, 39})
			} else if example.text == "package p\nmain :: proc() {@(static, rodata) x: [2]int = {1, 2}; x[0] = 2}\n" {
				testing.expect_value(t, messages[0].primary, source.Span{1, 64, 68})
			}
			if example.count == 3 && example.message == "Undeclared name: lost" {
				testing.expect_value(t, messages[0].primary.start, u64(52))
				testing.expect_value(t, messages[0].primary.end, u64(56))
				testing.expect_value(t, messages[1].message, "Undeclared name: gone")
				testing.expect_value(t, messages[1].primary.start, u64(81))
				testing.expect_value(t, messages[1].primary.end, u64(85))
				testing.expect_value(t, messages[2].message, "Undeclared name: absent")
				testing.expect_value(t, messages[2].primary.start, u64(106))
				testing.expect_value(t, messages[2].primary.end, u64(112))
			}
			if example.text == "package p\nmain :: proc() {_ = proc() -> proc() {for {(1 == 1) or_break lost}}}\n" ||
			   example.text == "package p\nmain :: proc() {_ = proc() -> proc() {outer: for {for {(1 == 1) or_break lost}}}}\n" ||
			   example.text == "package p\nmain :: proc() {_ = proc() -> proc() {for {defer (1 == 1) or_break lost}}}\n" ||
			   example.text == "package p\nmain :: proc() {_ = proc() -> proc() {for {(1 == 1) or_break _}}}\n" ||
			   example.text == "package p\nmain :: proc() {_ = proc() -> proc() {for {n := 2; (1 == 1) or_break n}}}\n" ||
			   example.text == "package p\nmain :: proc() {_ = proc() -> proc() {_: for {for {(1 == 1) or_break}}}}\n" {
				testing.expect_value(t, messages[1].message, "Missing return statement at the end of the procedure")
			}
			if example.message == "Undeclared name: value" {
				testing.expect_value(t, messages[0].primary.start, u64(33))
				testing.expect_value(t, messages[0].primary.end, u64(38))
			}
			if example.text == "package p\nmain :: proc() {flag :: true; {flag := false; when flag {_ = 1}; _ = flag}}\n" {
				testing.expect_value(t, messages[0].primary.start, u64(61))
				testing.expect_value(t, messages[0].primary.end, u64(65))
			}
			if example.text == "package p\nmain :: proc() {flag :: (true); {flag := (false); when (flag) {_ = (1)}; _ = (flag)}}\n" {
				testing.expect_value(t, messages[0].primary.start, u64(65))
				testing.expect_value(t, messages[0].primary.end, u64(71))
			}
			if example.message == "'fallthrough' statement not allowed within a type switch statement" {
				testing.expect_value(t, messages[0].primary.start, messages[0].primary.end)
				if example.count == 2 {
					testing.expect_value(t, messages[1].message, "Missing return statement at the end of the procedure")
				}
				if example.count == 3 {
					testing.expect_value(t, messages[0].primary.start, u64(110))
					testing.expect_value(t, messages[1].message, example.message)
					testing.expect_value(t, messages[1].primary.start, u64(252))
					testing.expect_value(t, messages[1].primary.end, u64(252))
					testing.expect_value(t, messages[2].message, "Missing return statement at the end of the procedure")
					testing.expect_value(t, messages[2].primary.start, u64(318))
					testing.expect_value(t, messages[2].primary.end, u64(318))
				}
			}
			if example.count == 2 && example.message == "Undeclared name: outer" {
				testing.expect(t, sort_source_findings(messages[:2], example.text, context.allocator))
				testing.expect_value(t, messages[0].primary.start, u64(57))
				testing.expect_value(t, messages[0].primary.end, u64(62))
				testing.expect_value(t, messages[1].message, example.message)
				testing.expect_value(t, messages[1].primary.start, u64(86))
				testing.expect_value(t, messages[1].primary.end, u64(91))
			}
			if example.message == "'unused' declared but not used" {
				start := u64(35)
				if example.text == "package p\n\nmain :: proc() {\n\tif true {unused := 1}\n}\n" {start = 38}
				testing.expect_value(t, messages[0].primary.start, start)
				testing.expect_value(t, messages[0].primary.end, start + 6)
			}
			if example.text == "package p\nf :: proc(x: $T) -> (a: T, b: T) {v := x == x; w := x == x; return v, w}\n" {
				testing.expect_value(t, messages[1].message, "Cannot assign value 'w' of type 'bool' to 'int' in return statement")
				testing.expect_value(t, messages[0].primary.start, u64(77))
				testing.expect_value(t, messages[0].primary.end, u64(78))
				testing.expect_value(t, messages[1].primary.start, u64(80))
				testing.expect_value(t, messages[1].primary.end, u64(81))
			}
			if example.text == "package p\nf :: proc(x: $T) -> (T, T) {_ = x; return}\n" {
				testing.expect_value(t, messages[0].primary.start, u64(45))
				testing.expect_value(t, messages[0].primary.end, u64(51))
			}
			if example.text == "package p\nf :: proc(x: $T) -> (a: T, b: T) {v := x == x; return v, x, x}\n" {
				testing.expect_value(t, messages[0].primary.start, u64(57))
				testing.expect_value(t, messages[0].primary.end, u64(71))
			}
			if example.message == "Label 'outer' can only be used with 'or_break'" ||
			   example.message == "A labelled 'or_break' cannot be used within a 'defer'" ||
			   example.message == "A labelled 'or_continue' cannot be used within a 'defer'" {
				for node, i in nodes {
					if node.kind != .Or_Branch_Expression {continue}
					child, child_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
					if !testing.expect_value(t, child_error, syntax.Error.None) {break}
					operator, operator_error := syntax.next_sibling(tree, child)
					if !testing.expect_value(t, operator_error, syntax.Error.None) {break}
					label, label_error := syntax.next_sibling(tree, operator)
					if !testing.expect_value(t, label_error, syntax.Error.None) || label == 0 {break}
					label_node, label_node_error := syntax.node(tree, label)
					if testing.expect_value(t, label_node_error, syntax.Error.None) {
						testing.expect_value(t, messages[0].primary, label_node.span)
					}
					break
				}
			}
			if example.message == "multiple default clauses" {
				testing.expect_value(t, messages[1].message, example.message)
				for message in messages[:2] {
					if testing.expect_value(t, len(message.labels), 1) {
						testing.expect_value(t, message.labels[0].message, "first")
						testing.expect_value(t, message.labels[0].span.start, u64(36))
						testing.expect_value(t, message.labels[0].span.end, u64(40))
					}
				}
				testing.expect_value(t, messages[0].primary.start, u64(42))
				testing.expect_value(t, messages[0].primary.end, u64(46))
				testing.expect_value(t, messages[1].primary.start, u64(48))
				testing.expect_value(t, messages[1].primary.end, u64(52))
			}
			if example.message == "Duplicate case '1'" {
				testing.expect_value(t, messages[1].message, "Duplicate case '+1'")
				for message in messages[:2] {
					if testing.expect_value(t, len(message.labels), 1) {
						testing.expect_value(t, message.labels[0].message, "previous case")
						testing.expect_value(t, message.labels[0].span.start, u64(43))
						testing.expect_value(t, message.labels[0].span.end, u64(44))
					}
				}
				testing.expect_value(t, messages[0].primary.start, u64(54))
				testing.expect_value(t, messages[1].primary.start, u64(63))
			}
			if example.message == "No return values expected" ||
			   example.message == "Expected 1 return values, got 2" ||
			   example.message == "Expected 2 return values, got 3" && example.text != "package p\nf :: proc(x: $T) -> (a: T, b: T) {v := x == x; return v, x, x}\n" ||
			   example.message == "Expected 3 return values, got 2" ||
			   example.message == "Expected 2 return values, got 1 (untyped integer)" ||
			   example.message == "Expected 2 return values, got 1 (int)" {
				start, end: u64
				switch example.message {
				case "No return values expected": start, end = 33, 34
				case "Expected 1 return values, got 2": start, end = 48, 59
				case "Expected 2 return values, got 3": start, end = 64, 78
				case "Expected 3 return values, got 2": start, end = 75, 86
				case "Expected 2 return values, got 1 (untyped integer)": start, end = 45, 53
				case "Expected 2 return values, got 1 (int)": start, end = 44, 52
				}
				testing.expect_value(t, messages[0].primary.start, start)
				testing.expect_value(t, messages[0].primary.end, end)
			}
			if example.message == "'fallthrough' statement in illegal position, expected at the end of a 'case' block" {
				for node, i in nodes {
					if node.kind != .Branch_Statement {continue}
					branch_op, branch_op_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
					if !testing.expect_value(t, branch_op_error, syntax.Error.None) {return}
					branch_node, branch_node_error := syntax.node(tree, branch_op)
					if !testing.expect_value(t, branch_node_error, syntax.Error.None) {return}
					testing.expect_value(t, messages[0].primary.start, branch_node.span.start)
					testing.expect_value(t, messages[0].primary.end, branch_node.span.start)
				}
				if example.count == 2 {
					testing.expect_value(t, messages[1].message, "Missing return statement at the end of the procedure")
				}
			}
			if example.message == "A labelled 'break' cannot be used within a 'defer'" ||
			   example.message == "A labelled 'continue' cannot be used within a 'defer'" {
				for node, i in nodes {
					if node.kind != .Branch_Statement {continue}
					operator, operator_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
					if !testing.expect_value(t, operator_error, syntax.Error.None) || operator == 0 {break}
					name, name_error := syntax.next_sibling(tree, operator)
					if !testing.expect_value(t, name_error, syntax.Error.None) || name == 0 {break}
					name_node, name_node_error := syntax.node(tree, name)
					if testing.expect_value(t, name_node_error, syntax.Error.None) {
						testing.expect_value(t, messages[0].primary, name_node.span)
					}
					break
				}
				if example.count == 2 {
					testing.expect_value(t, messages[1].message, "Missing return statement at the end of the procedure")
				}
			}
			if example.count == 2 && example.message == "Statements after this 'break' are never executed" {
				if example.text == "package p\nmain :: proc() {x := 1; break x; _ = x}\n" {
					testing.expect_value(t, messages[1].message, "'x' is not a label")
				} else {
					testing.expect_value(t, messages[1].message, "A labelled 'break' cannot be used within a 'defer'")
				}
			}
			label_finding := -1
			if example.message == "'x' is not a label" ||
			   example.message == "Label 'outer' can only be used with 'break'" ||
			   example.message == "'_' cannot be used as a value" {
				label_finding = 0
			} else if example.text == "package p\nmain :: proc() {x := 1; break x; _ = x}\n" {
				label_finding = 1
			} else if example.text == "package p\nmain :: proc() {outer: {continue outer; _ = 1}}\n" {
				label_finding = 1
				testing.expect_value(t, messages[1].message, "Label 'outer' can only be used with 'break'")
			}
			if label_finding >= 0 {
				for node, i in nodes {
					if node.kind != .Branch_Statement {continue}
					operator, operator_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
					if !testing.expect_value(t, operator_error, syntax.Error.None) || operator == 0 {break}
					name, name_error := syntax.next_sibling(tree, operator)
					if !testing.expect_value(t, name_error, syntax.Error.None) || name == 0 {break}
					name_node, name_node_error := syntax.node(tree, name)
					if testing.expect_value(t, name_node_error, syntax.Error.None) {
						testing.expect_value(t, messages[label_finding].primary, name_node.span)
					}
					break
				}
			}
			if example.message == "Duplicate label with the name 'outer'" {
				last := syntax.Node_ID(0)
				for node, i in nodes {
					if node.kind == .Label_Declaration {last = syntax.Node_ID(i + 1)}
				}
				name, name_error := syntax.first_child(tree, last)
				if testing.expect_value(t, name_error, syntax.Error.None) && name != 0 {
					name_node, name_node_error := syntax.node(tree, name)
					if testing.expect_value(t, name_node_error, syntax.Error.None) {
						testing.expect_value(t, messages[0].primary, name_node.span)
					}
				}
			}
			if example.message == "A label's name cannot be a blank identifier" {
				for node, i in nodes {
					if node.kind != .Label_Declaration {continue}
					blank_name, blank_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
					if testing.expect_value(t, blank_error, syntax.Error.None) && blank_name != 0 {
						name_node, name_node_error := syntax.node(tree, blank_name)
						if testing.expect_value(t, name_node_error, syntax.Error.None) {
							testing.expect_value(t, messages[0].primary, name_node.span)
						}
					}
					break
				}
				if example.text == "package p\nmain :: proc() {_: for {break _}}\n" {
					testing.expect_value(t, messages[1].message, "'_' cannot be used as a value")
				} else if example.text == "package p\nmain :: proc() {_ = proc() -> proc() {_: for {for {(1 == 1) or_break}}}}\n" {
					testing.expect_value(t, messages[1].message, "Missing return statement at the end of the procedure")
				} else {
					testing.expect_value(t, messages[1].message, "A label's name cannot be a blank identifier")
				}
			}
			if example.message == "'outer' is a label and cannot be used as an expression" {
				for node in nodes {
					if node.kind == .Identifier_Expression &&
					   example.text[int(node.span.start):int(node.span.end)] == "outer" {
						testing.expect_value(t, messages[0].primary, node.span)
						break
					}
				}
			}
			if example.message == "'using' has been disallowed as it is considered bad practice to use as a statement outside of immediate refactoring" {
				testing.expect_value(t, len(messages[0].notes), 1)
				if len(messages[0].notes) == 1 {
					testing.expect_value(t, messages[0].notes[0], "\tIf you do require it for refactoring purposes or legacy code, it can be enabled on a per-file basis with '#+feature using-stmt'")
				}
				for node in nodes {
					if node.kind == .Using_Statement {
						testing.expect_value(t, messages[0].primary, node.span)
						break
					}
				}
			}
			if example.message == "Non-boolean condition in 'for' statement" {
				for node, i in nodes {
					if node.kind != .Condition {continue}
					expression, child_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
					if testing.expect_value(t, child_error, syntax.Error.None) && expression != 0 {
						expression_node, node_error := syntax.node(tree, expression)
						if testing.expect_value(t, node_error, syntax.Error.None) {
							testing.expect_value(t, messages[0].primary, expression_node.span)
						}
					}
					break
				}
			}
			for node in nodes {
				if node.kind != .Branch_Statement {continue}
				if example.message == "'break' only allowed in non-inline loops or 'switch' statements" ||
				   example.message == "'continue' only allowed in non-inline loops" {
					testing.expect_value(t, messages[0].primary.start, node.span.start)
					testing.expect_value(t, messages[0].primary.end, node.span.start)
				} else if example.message == "Statements after this 'break' are never executed" ||
				          example.message == "Statements after this 'continue' are never executed" {
					testing.expect_value(t, messages[0].primary, node.span)
				}
				break
			}
		}
		if example.text == "package p\nmain :: proc() {}\n" {
			files[0].scope = universe
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
			files[0].scope = file
			wrong_type, wrong_error := semantic.artifact_integer(artifact, true, 64)
			if !testing.expect_value(t, wrong_error, semantic.Error.None) {return}
			if !testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[0].symbol, wrong_type), semantic.Error.None) {return}
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
		}
		input.retention_owner = 0
		testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
	}
}
