package main
U :: union #no_nil {int, string}
main :: proc() {
	a: [2]U
	_ = nil == a
}
