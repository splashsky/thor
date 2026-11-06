package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_group_poly_mixed, m3generics_group_poly_only,
// m3generics_group_poly_no_match and m3generics_group_poly_ambiguous.
@(test)
retained_generic_group_lists_template_candidates :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, notes: [6]string, count: int, accepted, concrete: bool}{
		{
			"package main\na :: proc \"contextless\" (x: $T/[]$E) -> bool {return true}\nb :: proc \"contextless\" (x: $T/[]$E/u8) -> bool {return false}\ng :: proc{a, b}\nu :: proc(){_ = g(x[:])}\n",
			"Ambiguous procedure group call 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • []u8", "\ta :: proc \"contextless\" ([]u8) -> bool at main.odin(2:1)", "\tb :: proc \"contextless\" ([]u8) -> bool at main.odin(3:1)", "", ""}, 4, false, false,
		},
		{
			"package main\na :: (proc \"contextless\" (x: ($T/([]($E)))) -> (bool) {return (true)})\nb :: (proc \"contextless\" (x: ($T/([]($E/(u8))))) -> (bool) {return (false)})\ng :: (proc{a, b})\nu :: proc(){_ = (g)((x[:]))}\n",
			"Ambiguous procedure group call '(g)' that match with the given arguments",
			{"\tGiven argument types:", "\t • []u8", "\ta :: proc \"contextless\" ([]u8) -> bool at main.odin(2:1)", "\tb :: proc \"contextless\" ([]u8) -> bool at main.odin(3:1)", "", ""}, 4, false, false,
		},
		{
			"package main\na :: #force_inline proc \"contextless\" (x: $T/[]$E) -> bool {return true}\nb :: #force_no_inline proc \"contextless\" (x: $T/[]$E/u8) -> bool {return false}\ng :: proc{a, b}\nu :: proc(){_ = g(x)}\n",
			"Ambiguous procedure group call 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • []u8", "\ta :: proc \"contextless\" ([]u8) -> bool at main.odin(2:1)", "\tb :: proc \"contextless\" ([]u8) -> bool at main.odin(3:1)", "", ""}, 4, false, false,
		},
		{
			"package main\na :: #force_inline proc \"contextless\" (x: $T/[]$E) -> bool {return true}\nb :: #force_no_inline proc \"contextless\" (x: $T/[]$E/u8) -> bool {return false}\ng :: proc{a, b}\nu :: proc(){_ = g(x)}\n",
			"", {"", "\t • []u16", "", "", "", ""}, 0, true, false,
		},
		{
			"package main\na :: proc \"contextless\" (x: $T) -> int {return 1}\nb :: proc \"contextless\" (x: $T/[]$E) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(x)}\n",
			"", {"", "\t • []u8", "", "", "", ""}, 0, true, false,
		},
		{
			"package main\na :: proc(x: $T, y: int) -> bool {return false}\nb :: proc(x: int, y: $U) -> int {return 1}\ng :: proc{a, b}\nu :: proc(){_ = g(x, y)}\n",
			"No procedures or ambiguous call for procedure group 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • bool", "\t • bool", "Did you mean one of the following overloads?", "\tmain.a :: proc(x: $T, y: int) -> bool at main.odin(2:1)", "\tmain.b :: proc(x: int, y: $U) -> int  at main.odin(3:1)"}, 6, false, false,
		},
		{
			"package main\na :: proc(x: $T, y: int) -> bool {return false}\nb :: proc(x: int, y: $U) -> int {return 1}\ng :: proc{a, b}\nu :: proc(){_ = g(3, 3)}\n",
			"Ambiguous procedure group call 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • untyped integer", "\t • untyped integer", "\ta :: proc(int, int) -> bool at main.odin(2:1)", "\tb :: proc(int, int) -> int at main.odin(3:1)", ""}, 5, false, false,
		},
		{
			"package main\na :: proc(x: $T, y: $U) -> T {return x}\nb :: proc(x: $V, y: int) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(x, y)}\n",
			"", {}, 0, true, false,
		},
		{
			"package main\na :: proc(x: $T) -> T {return x}\nb :: proc(x: int) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(x)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(x: $T) -> T {return x}\nb :: proc(x: int) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(z)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(left: $T, right: $U) -> T {return left}\nb :: proc(left: int, right: bool) -> int {return 1}\ng :: proc{a, b}\nu :: proc(){_ = g(right=2, left=x)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(left: $T, right: int) -> T {return left}\nb :: proc(left: int, right: bool) -> int {return 1}\ng :: proc{a, b}\nu :: proc(){_ = g(right=2, left=x)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(left: $T, right: $U) -> T {return left}\nb :: proc(x: int, y: bool) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(x, right=2)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(left: $T, right: $U) -> T {return left}\nb :: proc(x: int, y: bool) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(z, y=x)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(left: $T, right: int) -> T {return left}\nb :: proc(left: int, right: bool) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(right=y, left=z)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(left: $T, right: int) -> bool {return true}\nb :: proc(left: int, right: bool) -> int {return 1}\ng :: proc{a, b}\nu :: proc(){_ = g(right=x, left=y)}\n",
			"No procedures or ambiguous call for procedure group 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • right = bool", "\t • left = bool", "Did you mean one of the following overloads?", "\tmain.a :: proc(left: $T, right: int) -> bool  at main.odin(2:1)", "\tmain.b :: proc(left: int, right: bool) -> int at main.odin(3:1)"}, 6, false, true,
		},
		{
			"package main\na :: proc(#any_int x: int, y: $T) -> T {return y}\nb :: proc(x: i64, y: bool) -> int {return 1}\ng :: proc{a, b}\nu :: proc(){_ = g(w, y)}\n",
			"", {}, 0, true, true,
		},
		{
			"package main\na :: proc(#any_int x: int, y: $T) -> T {return y}\nb :: proc(x: int, y: bool) -> int {return 1}\ng :: proc{a, b}\nu :: proc(){_ = g(x, y)}\n",
			"No procedures or ambiguous call for procedure group 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • bool", "\t • bool", "Did you mean one of the following overloads?", "\tmain.a :: proc(#any_int x: int, y: $T) -> T at main.odin(2:1)", "\tmain.b :: proc(x: int, y: bool) -> int      at main.odin(3:1)"}, 6, false, true,
		},
	}) {
	text := example.text
	bundle := check_text("main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	runtime, _ := semantic.artifact_scope(artifact, 0, .Package)
	members, _ := semantic.artifact_scope(artifact, 0, .Block)
	context_type, _ := semantic.artifact_struct(artifact, members)
	_, _ = semantic.artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	declarations: [4]semantic.Collected_Declaration
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 4) {return}
	for declaration in declarations {testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)}
	boolean_name, _ := semantic.lookup_name(artifact, universe, "bool")
	boolean, _ := semantic.symbol_type(artifact, boolean_name)
	for name in ([?]string{"x", "y"}) {
		type := boolean
		if name == "x" && (example.notes[1] == "\t • []u8" || example.notes[1] == "\t • []u16") {
			element_name := "u8" if example.notes[1] == "\t • []u8" else "u16"
			element_symbol, _ := semantic.lookup_name(artifact, universe, element_name)
			element, _ := semantic.symbol_type(artifact, element_symbol)
			type, _ = semantic.artifact_slice(artifact, element)
		}
		symbol, _ := semantic.artifact_symbol(artifact, name, file, .Variable, type, false, {})
		testing.expect_value(t, semantic.retained_register_resolved_entity(checker, symbol, .Variable), semantic.Error.None)
	}
	int_name, _ := semantic.lookup_name(artifact, universe, "int")
	integer, _ := semantic.symbol_type(artifact, int_name)
	z, _ := semantic.artifact_symbol(artifact, "z", file, .Variable, integer, false, {})
	testing.expect_value(t, semantic.retained_register_resolved_entity(checker, z, .Variable), semantic.Error.None)
	i8_name, _ := semantic.lookup_name(artifact, universe, "i8")
	i8_type, _ := semantic.symbol_type(artifact, i8_name)
	w, _ := semantic.artifact_symbol(artifact, "w", file, .Variable, i8_type, false, {})
	testing.expect_value(t, semantic.retained_register_resolved_entity(checker, w, .Variable), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	locations := [?]semantic.Retained_Source_Location_File{{file = 1, path = "main.odin"}}
	messages: [2]diagnostic.Message
	notes: [8]string
	storage: [4096]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		source_location_files = locations[:], diagnostics = &sink, number_reader = number_reader, text_reader = reader,
		runtime_scope = runtime, context_availability = .Available,
	}
	report: semantic.Uncovered_Report
	if example.concrete {
		input.node, input.retention_owner = declarations[1].declaration, declarations[1].symbol
		signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declarations[1].symbol, &report)
		testing.expect_value(t, signature_error, semantic.Error.None)
		testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[1].symbol, signature), semantic.Error.None)
		testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declarations[1].symbol, .Value), semantic.Error.None)
		input.retention_owner = 0
	}
	input.node = declarations[2].declaration
	_, group_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	testing.expectf(t, group_error == .None, "group: %v %v; %s", group_error, report.first_kind, text)
	for node, index in nodes {if node.kind == .Call_Expression {input.node = syntax.Node_ID(index + 1); break}}
	value, error := semantic.check_retained_expression(input, &report)
	testing.expectf(t, error == .None, "call: %v %v; %s", error, report.first_kind, text)
	if example.accepted {
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Value)
		equal, equal_error := semantic.types_equal(artifact, value.type, boolean)
		testing.expect_value(t, equal_error, semantic.Error.None)
		testing.expect(t, equal)
		testing.expect_value(t, sink.message_count, 0)
	} else if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, example.message)
		if testing.expect_value(t, len(messages[0].notes), example.count) {
			for i in 0..<example.count {testing.expect_value(t, messages[0].notes[i], example.notes[i])}
		}
	}
	}
}
