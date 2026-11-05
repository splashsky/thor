package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3decl_when_nested_selected and m3decl_when_nested_selected_wrapped.
@(test)
retained_when_nested_condition_sees_selected_constant :: proc(t: ^testing.T) {
	text := "package p\nwhen true { enabled :: true; when enabled { selected :: true } }\n"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Package, span = {1, 0, 7}},
		{kind = .Identifier, span = {1, 8, 9}, origin = 2},
		{kind = .Semicolon, span = {1, 9, 9}, origin = 3, synthetic = true},
		{kind = .Kw_When, span = {1, 10, 14}, origin = 4},
		{kind = .Identifier, span = {1, 15, 19}, origin = 6},
		{kind = .Open_Brace, span = {1, 20, 21}, origin = 8},
		{kind = .Identifier, span = {1, 22, 29}, origin = 10},
		{kind = .Colon, span = {1, 30, 31}, origin = 12},
		{kind = .Colon, span = {1, 31, 32}, origin = 13},
		{kind = .Identifier, span = {1, 33, 37}, origin = 15},
		{kind = .Semicolon, span = {1, 37, 38}, origin = 16},
		{kind = .Kw_When, span = {1, 39, 43}, origin = 18},
		{kind = .Identifier, span = {1, 44, 51}, origin = 20},
		{kind = .Open_Brace, span = {1, 52, 53}, origin = 22},
		{kind = .Identifier, span = {1, 54, 62}, origin = 24},
		{kind = .Colon, span = {1, 63, 64}, origin = 26},
		{kind = .Colon, span = {1, 64, 65}, origin = 27},
		{kind = .Identifier, span = {1, 66, 70}, origin = 29},
		{kind = .Close_Brace, span = {1, 71, 72}, origin = 31},
		{kind = .Close_Brace, span = {1, 73, 74}, origin = 33},
		{kind = .Semicolon, span = {1, 74, 74}, origin = 34, synthetic = true},
		{kind = .EOF, span = {1, 75, 75}, origin = 35},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 75}, tokens = {0, 22}},
		{kind = .Package_Clause, parent = 1, span = {1, 0, 9}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {1, 8, 9}, tokens = {1, 2}},
		{kind = .When_Statement, parent = 1, span = {1, 10, 74}, tokens = {3, 20}},
		{kind = .Operator, parent = 4, span = {1, 10, 14}, tokens = {3, 4}},
		{kind = .Condition, parent = 4, span = {1, 15, 19}, tokens = {4, 5}},
		{kind = .Value_Region, parent = 6, span = {1, 15, 19}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 15, 19}, tokens = {4, 5}},
		{kind = .Block_Statement, parent = 4, span = {1, 20, 74}, tokens = {5, 20}},
		{kind = .Value_Declaration, parent = 9, span = {1, 22, 37}, tokens = {6, 10}},
		{kind = .Name, parent = 10, span = {1, 22, 29}, tokens = {6, 7}},
		{kind = .Value_Region, parent = 10, span = {1, 33, 37}, tokens = {9, 10}},
		{kind = .Expression_List, parent = 12, span = {1, 33, 37}, tokens = {9, 10}},
		{kind = .Identifier_Expression, parent = 13, span = {1, 33, 37}, tokens = {9, 10}},
		{kind = .When_Statement, parent = 9, span = {1, 39, 72}, tokens = {11, 19}},
		{kind = .Operator, parent = 15, span = {1, 39, 43}, tokens = {11, 12}},
		{kind = .Condition, parent = 15, span = {1, 44, 51}, tokens = {12, 13}},
		{kind = .Value_Region, parent = 17, span = {1, 44, 51}, tokens = {12, 13}},
		{kind = .Identifier_Expression, parent = 18, span = {1, 44, 51}, tokens = {12, 13}},
		{kind = .Block_Statement, parent = 15, span = {1, 52, 72}, tokens = {13, 19}},
		{kind = .Value_Declaration, parent = 20, span = {1, 54, 70}, tokens = {14, 18}},
		{kind = .Name, parent = 21, span = {1, 54, 62}, tokens = {14, 15}},
		{kind = .Value_Region, parent = 21, span = {1, 66, 70}, tokens = {17, 18}},
		{kind = .Expression_List, parent = 23, span = {1, 66, 70}, tokens = {17, 18}},
		{kind = .Identifier_Expression, parent = 24, span = {1, 66, 70}, tokens = {17, 18}},
		{kind = .Empty_Statement, parent = 1, span = {1, 74, 74}, tokens = {20, 21}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 4, snapshot = snapshot,
		description = target.windows_amd64(), declaration_files = files[:], scratch = context.allocator,
	}
	declarations: [2]Collected_Declaration
	report: Uncovered_Report
	count, error := retained_collect_when(input, declarations[:], &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, count, 2)
	_, lookup_error := lookup_name(artifact, file, "selected")
	testing.expect_value(t, lookup_error, Error.None)
}
