package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_type_switch_checks_variant_binding :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, error: semantic.Error, message: string, notes: [3]string}{
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case int: _ = v + 1}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case int: _ = v + 1; case bool: _ = !v}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case int, bool: _ = v}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch _ in x {case int:; case bool:}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case: _ = v}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case nil: _ = v; case int: _ = v + 1}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case nil, int: _ = v}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case int: _ = v + 1; case nil: _ = v}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch &v in x {case int: v = 1}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch &v in (x) {case int, bool: v = v}}\n", .None, "", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch &q in x {case int: q = 1}}\n", .None, "The element variable 'q' cannot be made addressable", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch &q in x {case int: q = 1; case int:}}\n", .None, "Unhandled switch case: bool", {"\tSuggestion: Was '#partial switch' wanted?", "", ""}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case int: _ = v}}\n", .None, "Unhandled switch case: bool", {"\tSuggestion: Was '#partial switch' wanted?", "", ""}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case int:; case:}}\n", .None, "Unhandled switch case: bool", {"\tSuggestion: Was '#partial switch' wanted?", "", ""}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case int:; case int:}}\n", .None, "Unhandled switch case: bool", {"\tSuggestion: Was '#partial switch' wanted?", "", ""}},
		{"package p\nU :: union {int, bool, string}\nmain :: proc() {switch v in x {case int:}}\n", .None, "Unhandled switch cases:", {"\tbool", "\tstring", ""}},
		{"package p\nU :: union {^int, ^bool}\nmain :: proc() {switch v in x {case ^int: _ = v}}\n", .None, "Unhandled switch case: ^bool", {"\tSuggestion: Was '#partial switch' wanted?", "", ""}},
		{"package p\nU :: union {int, Alias, ^Alias}\nmain :: proc() {switch v in (x) {case int: _ = v}}\n", .None, "Unhandled switch cases:", {"\tA", "\t^A", ""}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case (string): _ = v}}\n", .None, "Unknown variant type, got 'string'", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case ^int: _ = v}}\n", .None, "Unknown variant type, got '^int'", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case ^Alias: _ = v}}\n", .None, "Unknown variant type, got '^A'", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case q.B: _ = v}}\n", .None, "Unknown variant type, got 'B'", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case string: _ = v; case int: _ = v}}\n", .None, "Unhandled switch case: bool", {"\tSuggestion: Was '#partial switch' wanted?", "", ""}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case int:; case int:}}\n", .None, "Duplicate type case 'int'", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case (int):; case ((int)):}}\n", .None, "Duplicate type case '((int))'", {}},
		{"package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case int, int: _ = v}}\n", .None, "Duplicate type case 'int'", {}},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		union_node, statement := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Union_Type {union_node = syntax.Node_ID(i + 1)}
			if node.kind == .Control_Directive_Statement ||
			   node.kind == .Type_Switch_Statement && statement == 0 {statement = syntax.Node_ID(i + 1)}
		}
		@(test)
		retained_any_type_switch_checks_cases :: proc(t: ^testing.T) {
			for example in ([?]struct {text, message: string, count: int}{
				{"package p\nmain :: proc() {switch v in x {case int: _ = v + 1; case bool: _ = !v; case: _ = v}}\n", "", 0},
				{"package p\nmain :: proc() {switch v in x {case int, bool: _ = v}}\n", "", 0},
				{"package p\nmain :: proc() {switch v in x {case nil: _ = v; case int: _ = v + 1}}\n", "", 0},
				{"package p\nmain :: proc() {switch v in x {case nil, int: _ = v}}\n", "", 0},
				{"package p\nmain :: proc() {switch v in x {case bool: _ = !v; case: _ = v}}\n", "", 0},
				{"package p\nmain :: proc() {switch &v in x {case int: v = 1}}\n", "", 0},
				{"package p\nmain :: proc() {switch &q in x {case int: q = 1}}\n", "", 0},
				{"package p\nmain :: proc() {switch &v in (x) {case int, bool: v = v; case: v = v}}\n", "", 0},
				{"package p\nmain :: proc() {switch v in x {case (nil):; case nil:}}\n", "'nil' case has already been handled previously", 1},
				{"package p\nmain :: proc() {switch v in x {case int:; case (int):}}\n", "Duplicate type case '(int)'", 1},
				{"package p\nmain :: proc() {#partial switch v in x {case int:; case (int):}}\n", "#partial switch statement may only be used with a union", 2},
			}) {
				bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
				                     inspect_package = true, file_id = 1, keep_parsed = true)
				defer check_free(&bundle)
				if !testing.expect(t, bundle.front_parsed != nil) {return}
				nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
				tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
				defer syntax.destroy_tree(&tree)
				statement := syntax.Node_ID(0)
				for node, i in nodes {
					if node.kind == .Control_Directive_Statement || node.kind == .Type_Switch_Statement {statement = syntax.Node_ID(i + 1); break}
				}
				if !testing.expect(t, statement != 0) {return}
				artifact, artifact_error := semantic.create_artifact(context.allocator)
				if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
				defer semantic.destroy_artifact(&artifact)
				checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
				if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
						defer semantic.destroy_retained_checker(&checker)
						universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
						scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
				if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
				any_symbol, lookup_error := semantic.lookup_name(artifact, universe, "any")
				if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
				any_type, type_error := semantic.symbol_type(artifact, any_symbol)
				if !testing.expect_value(t, type_error, semantic.Error.None) {return}
				if example.text == "package p\nmain :: proc() {switch v in x {case bool: _ = !v; case: _ = v}}\n" ||
				   example.text == "package p\nmain :: proc() {switch &q in x {case int: q = 1}}\n" {
					any_type, type_error = semantic.artifact_pointer(artifact, any_type)
					if !testing.expect_value(t, type_error, semantic.Error.None) {return}
				}
				variable, variable_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, any_type, false, {})
				if !testing.expect_value(t, variable_error, semantic.Error.None) ||
				   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, variable, .Variable), semantic.Error.None) {return}
				messages: [4]diagnostic.Message
				labels: [4]diagnostic.Label
				buffer: [512]u8
				sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = buffer[:]}
				input := semantic.Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, node = statement, snapshot = bundle.snapshot,
					description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
					number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
				}
				report: semantic.Uncovered_Report
				got := semantic.check_retained_statement(input, &report)
				testing.expectf(t, got == .None, "%q: got %v (first %v at %v)",
				                example.text, got, report.first_kind, report.first)
				if testing.expect_value(t, sink.message_count, example.count) && example.count > 0 {
					testing.expect_value(t, messages[0].message, example.message)
					if example.count == 2 {
						testing.expect_value(t, messages[1].message, "Duplicate type case '(int)'")
						for node in nodes {
							if node.kind == .Type_Switch_Statement {
								testing.expect_value(t, messages[0].primary, node.span)
								break
							}
						}
					}
					last := messages[example.count - 1]
					if testing.expect_value(t, len(last.labels), 1) {
						if example.message == "'nil' case has already been handled previously" {
							testing.expect_value(t, last.labels[0].message, " 'nil' was already previously seen")
							testing.expect_value(t, last.labels[0].span.start, u64(46))
							testing.expect_value(t, last.primary.start, u64(59))
							testing.expect_value(t, last.primary.end, u64(62))
						} else {
							testing.expect_value(t, last.labels[0].message, "previous type case")
						}
					}
				}
			}
		}
		if !testing.expect(t, union_node != 0 && statement != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		scope, _ := semantic.artifact_scope(artifact, file, .Procedure)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		integer_symbol, _ := semantic.lookup_name(artifact, universe, "int")
		integer_type, _ := semantic.symbol_type(artifact, integer_symbol)
		named_type, named_error := semantic.artifact_distinct(artifact, integer_type)
		if !testing.expect_value(t, named_error, semantic.Error.None) {return}
		_, name_error := semantic.artifact_symbol(artifact, "A", scope, .Type_Name, named_type, false, {})
		if !testing.expect_value(t, name_error, semantic.Error.None) {return}
		alias_type, alias_error := semantic.artifact_alias(artifact, named_type)
		if !testing.expect_value(t, alias_error, semantic.Error.None) {return}
		alias, alias_symbol_error := semantic.artifact_symbol(artifact, "Alias", scope, .Type_Name, alias_type, false, {})
		if !testing.expect_value(t, alias_symbol_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.artifact_mark_symbol_alias(artifact, alias), semantic.Error.None) {return}
		foreign_pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		foreign_type, foreign_error := semantic.artifact_distinct(artifact, integer_type)
		if !testing.expect_value(t, foreign_error, semantic.Error.None) {return}
		_, foreign_symbol_error := semantic.artifact_symbol(artifact, "B", foreign_pkg, .Type_Name, foreign_type, false, {})
		if !testing.expect_value(t, foreign_symbol_error, semantic.Error.None) {return}
		_, import_error := semantic.collect_retained_import(checker, file, foreign_pkg, "q", {1, 0, 1})
		if !testing.expect_value(t, import_error, semantic.Error.None) {return}
		messages: [8]diagnostic.Message
		labels: [8]diagnostic.Label
		notes: [8]string
		buffer: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = union_node, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		union_operand, union_error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, union_error, semantic.Error.None) ||
		   !testing.expect_value(t, union_operand.mode, semantic.Addressing_Mode.Type) {return}
		x_type := union_operand.type
		if example.text == "package p\nU :: union {int, bool}\nmain :: proc() {#partial switch v in x {case int: _ = v + 1; case nil: _ = v}}\n" ||
		   example.text == "package p\nU :: union {int, bool}\nmain :: proc() {#partial switch &v in x {case int: v = 1}}\n" ||
		   example.text == "package p\nU :: union {int, bool}\nmain :: proc() {#partial switch &v in (x) {case int, bool: v = v}}\n" {
			pointer, type_error := semantic.artifact_pointer(artifact, x_type)
			if !testing.expect_value(t, type_error, semantic.Error.None) {return}
			x_type = pointer
		}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, x_type, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Variable), semantic.Error.None) {return}
		input.node = statement
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v (first %v at %v)",
		                example.text, got, example.error, report.first_kind, report.first)
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 3 if example.text == "package p\nU :: union {int, bool}\nmain :: proc() {switch &q in x {case int: q = 1; case int:}}\n" else 2 if example.text == "package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case int:; case int:}}\n" || example.text == "package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case string: _ = v; case int: _ = v}}\n" else 1) {
			testing.expect_value(t, messages[0].message, example.message)
			if sink.message_count == 3 {
				testing.expect_value(t, messages[1].message, "The element variable 'q' cannot be made addressable")
				testing.expect_value(t, messages[2].message, "Duplicate type case 'int'")
			}
			if sink.message_count == 2 && example.text != "package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case string: _ = v; case int: _ = v}}\n" {
				testing.expect_value(t, messages[1].message, "Duplicate type case 'int'")
				if testing.expect_value(t, len(messages[1].labels), 1) {
					testing.expect_value(t, messages[1].labels[0].message, "previous type case")
				}
			}
			if sink.message_count == 2 && example.text == "package p\nU :: union {int, bool}\nmain :: proc() {switch v in x {case string: _ = v; case int: _ = v}}\n" {
				testing.expect_value(t, messages[1].message, "Unknown variant type, got 'string'")
				testing.expect_value(t, messages[1].primary.start, u64(69))
				testing.expect_value(t, messages[1].primary.end, u64(75))
			}
			if example.message == "Unknown variant type, got 'string'" {
				testing.expect_value(t, messages[0].primary.start, u64(78))
				testing.expect_value(t, messages[0].primary.end, u64(86))
			}
			if example.message == "The element variable 'q' cannot be made addressable" {
				testing.expect_value(t, messages[0].primary.start, u64(66))
				testing.expect_value(t, messages[0].primary.end, u64(66))
			}
			if example.notes[0] != "" {
				note_count := 0
				for note in example.notes {if note != "" {note_count += 1}}
				if testing.expect_value(t, len(messages[0].notes), note_count) {
					for i in 0..<note_count {testing.expect_value(t, messages[0].notes[i], example.notes[i])}
				}
				for node in nodes {
					if node.kind != .Type_Switch_Statement {continue}
					testing.expect_value(t, messages[0].primary.start, node.span.start)
					testing.expect_value(t, messages[0].primary.end, node.span.start)
					break
				}
			} else if example.message != "Unknown variant type, got 'string'" &&
			          example.message != "Unknown variant type, got '^int'" &&
			          example.message != "Unknown variant type, got '^A'" &&
			          example.message != "Unknown variant type, got 'B'" &&
			          example.message != "The element variable 'q' cannot be made addressable" &&
			          testing.expect_value(t, len(messages[0].labels), 1) {
				testing.expect_value(t, messages[0].labels[0].message, "previous type case")
				for node, i in nodes {
					if node.kind != .Case_Clause {continue}
					if messages[0].primary.start < node.span.start || messages[0].primary.end > node.span.end {continue}
					operator, operator_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
					if !testing.expect_value(t, operator_error, syntax.Error.None) {return}
					operator_node, node_error := syntax.node(tree, operator)
					if !testing.expect_value(t, node_error, syntax.Error.None) {return}
					testing.expect_value(t, messages[0].labels[0].span, operator_node.span)
				}
			}
			input.diagnostics = nil
			testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		}
	}
}
