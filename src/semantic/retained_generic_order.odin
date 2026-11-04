package semantic

@(private="package")
Retained_Generic_Rank :: struct {
	member: Retained_Operand,
	score:  i64,
	signature: string,
}

@(private="package")
retained_generic_order :: proc(ranks: []Retained_Generic_Rank) {
	remaining := ranks
	for len(remaining) > 8 {
		last := len(remaining) - 1
		remaining[0], remaining[len(remaining) / 2] = remaining[len(remaining) / 2], remaining[0]
		if remaining[1].score < remaining[last].score {
			remaining[1], remaining[last] = remaining[last], remaining[1]
		}
		if remaining[0].score < remaining[last].score {
			remaining[0], remaining[last] = remaining[last], remaining[0]
		}
		if remaining[1].score < remaining[0].score {
			remaining[1], remaining[0] = remaining[0], remaining[1]
		}
		pivot := remaining[0].score
		left, right := 1, last
		for {
			left += 1
			for remaining[left].score > pivot {left += 1}
			right -= 1
			for remaining[right].score < pivot {right -= 1}
			if left > right {break}
			remaining[left], remaining[right] = remaining[right], remaining[left]
		}
		remaining[0], remaining[right] = remaining[right], remaining[0]
		before, after := remaining[:right], remaining[left:]
		if len(before) < len(after) {
			retained_generic_order(before)
			remaining = after
		} else {
			retained_generic_order(after)
			remaining = before
		}
	}
	for i in 1..<len(remaining) {
		j := i
		for j > 0 && remaining[j].score > remaining[j - 1].score {
			remaining[j], remaining[j - 1] = remaining[j - 1], remaining[j]
			j -= 1
		}
	}
}
