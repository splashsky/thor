package semantic

import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_program_sizes_foreign_queues_from_foreign_entities :: proc(t: ^testing.T) {
	spec := [?]Retained_Flow_Test_Node{
		{.File, 0},
		{.Foreign_Block_Declaration, 1},
		{.Foreign_Value_Declaration, 2}, {.Name_List, 3}, {.Name, 4}, {.Name, 4},
		{.When_Statement, 2}, {.Foreign_Value_Declaration, 7}, {.Name_List, 8}, {.Name, 9},
		{.Name, 1},
		{.Foreign_Import_Declaration, 1}, {.Foreign_Path_List, 12}, {.Name, 13},
	}
	snapshot, tree, valid := retained_flow_test_tree(spec[:])
	if !testing.expect(t, valid) {return}
	defer source.destroy_snapshot(&snapshot)
	defer syntax.destroy_tree(&tree)
	paths := [?]Retained_Foreign_Import_Path{{file = 1, declaration = syntax.Node_ID(12), path = "library"}}
	blocks, members, whens, imports, unproven, error := retained_program_foreign_capacity(tree, paths[:])
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, blocks, 1)
	testing.expect_value(t, members, 3)
	testing.expect_value(t, whens, 1)
	testing.expect_value(t, imports, 1)
	testing.expect_value(t, unproven, source.Span{})
}
