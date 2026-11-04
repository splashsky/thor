package semantic

import "core:testing"

// Reference: m3generics_group_ambiguous_sixteen and its wrapped form.
@(test)
retained_generic_order_matches_sixteen_equal_candidates :: proc(t: ^testing.T) {
	ranks: [16]Retained_Generic_Rank
	for &rank, index in ranks {
		rank.member.symbol = Symbol_ID(index + 1)
	}
	retained_generic_order(ranks[:])
	expected := [?]Symbol_ID{10, 2, 15, 14, 13, 12, 11, 9, 1, 8, 7, 6, 5, 4, 3, 16}
	for rank, index in ranks {
		testing.expect_value(t, rank.member.symbol, expected[index])
	}
}
