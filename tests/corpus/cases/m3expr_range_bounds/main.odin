package main
Choice :: enum {First, Last}
sum :: proc(a, b: int) -> int {
	total := 0
	for i in a..<b { total += i }
	for i in 1..=3 { total += i }
	for i in Choice.First..=Choice.Last { _ = i }
	switch 1.0 {
	case 0.5..<1.5: total += 1
	}
	return total
}
main :: proc() {}
