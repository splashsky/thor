package semantic

import "core:testing"

@(private="package")
obligation_symbol :: proc(t: ^testing.T, artifact: Artifact, scope: Scope_ID, type: Type_ID, name: string) -> Symbol_ID {
	id, error := artifact_symbol(artifact, name, scope, .Procedure, type, false, {})
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(test)
obligations_keep_source_order :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	first := obligation_symbol(t, artifact, root, integer, "first")
	second := obligation_symbol(t, artifact, root, integer, "second")
	third := obligation_symbol(t, artifact, root, integer, "third")
	if first == 0 || second == 0 || third == 0 {
		return
	}
	one, _ := artifact_obligation(artifact, .Ordinary, first, Provenance{.Source_Text, {}, 0, 0}, true)
	two, _ := artifact_obligation(artifact, .Ordinary, second, Provenance{.Source_Text, {}, 0, 0}, false)
	three, _ := artifact_obligation(artifact, .Ordinary, third, Provenance{.Source_Text, {}, 0, 0}, true)
	testing.expect_value(t, one, Obligation_ID(1))
	testing.expect_value(t, two, Obligation_ID(2))
	testing.expect_value(t, three, Obligation_ID(3))
	order := [3]Symbol_ID{first, second, third}
	for expected, i in order {
		info, info_error := obligation_info(artifact, Obligation_ID(i + 1))
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.symbol, expected)
		testing.expect_value(t, info.kind, Obligation_Kind.Ordinary)
	}
	unused, _ := obligation_info(artifact, two)
	testing.expect(t, !unused.referenced, "unreferenced obligations stay recorded")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
every_context_is_representable :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	symbol := obligation_symbol(t, artifact, root, integer, "subject")
	if symbol == 0 {
		return
	}
	cases := [6]Obligation{
		{.Ordinary, symbol, Provenance{.Source_Text, {}, 0, 0}, true},
		{.Generic, symbol, Provenance{.Source_Text, {}, 0, 0}, false},
		{.Instantiation, symbol, Provenance{.Instantiation_Site, {}, symbol, 0}, true},
		{.Selected, symbol, Provenance{.Selection_Branch, {}, 0, 2}, true},
		{.Inactive, symbol, Provenance{.Selection_Branch, {}, 0, 3}, false},
		{.Foreign, symbol, Provenance{.Import_Edge, {}, symbol, 0}, false},
	}
	for want, i in cases {
		id, append_error := artifact_obligation(artifact, want.kind, want.symbol, want.provenance, want.referenced)
		testing.expect_value(t, append_error, Error.None)
		testing.expect_value(t, id, Obligation_ID(i + 1))
		got, info_error := obligation_info(artifact, id)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, got, want)
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
obligation_appends_fail_closed :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	symbol := obligation_symbol(t, artifact, root, integer, "subject")
	if symbol == 0 {
		return
	}
	_, kind_error := artifact_obligation(artifact, .Invalid, symbol, Provenance{.Source_Text, {}, 0, 0}, true)
	testing.expect_value(t, kind_error, Error.Invalid_Kind)
	_, symbol_error := artifact_obligation(artifact, .Ordinary, 99, Provenance{.Source_Text, {}, 0, 0}, true)
	testing.expect_value(t, symbol_error, Error.Invalid_Symbol)
	_, provenance_kind_error := artifact_obligation(artifact, .Ordinary, symbol, Provenance{.Invalid, {}, 0, 0}, true)
	testing.expect_value(t, provenance_kind_error, Error.Invalid_Kind)
	_, provenance_symbol_error := artifact_obligation(artifact, .Ordinary, symbol, Provenance{.Source_Text, {}, 99, 0}, true)
	testing.expect_value(t, provenance_symbol_error, Error.Invalid_Symbol)
	_, query_error := obligation_info(artifact, 1)
	testing.expect_value(t, query_error, Error.Invalid_Obligation)
	_, nil_error := obligation_info(Artifact(nil), 1)
	testing.expect_value(t, nil_error, Error.Invalid_Artifact)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
publish_catches_obligation_corruption :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	symbol := obligation_symbol(t, artifact, root, integer, "subject")
	if symbol == 0 {
		return
	}
	_, _ = artifact_obligation(artifact, .Ordinary, symbol, Provenance{.Source_Text, {}, 0, 0}, true)
	data := (^Artifact_Data)(artifact)
	data.obligations[0].symbol = 99
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
	data.obligations[0].symbol = symbol
	data.obligations[0].provenance.kind = .Invalid
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	data.obligations[0].provenance.kind = .Source_Text
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
sealed_artifact_rejects_obligations :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	symbol := obligation_symbol(t, artifact, root, integer, "subject")
	if symbol == 0 {
		return
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	_, append_error := artifact_obligation(artifact, .Ordinary, symbol, Provenance{.Source_Text, {}, 0, 0}, true)
	testing.expect_value(t, append_error, Error.Published)
}
