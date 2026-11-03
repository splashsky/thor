package main
f :: proc(x: [1]int) {
	_ = #force_inline len(x)
	_ = #force_no_inline len(x)
	_ = #force_inline expand_to_tuple(x)
}
main :: proc() {}
