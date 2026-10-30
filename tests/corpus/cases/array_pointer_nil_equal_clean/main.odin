package main
main :: proc() {
	a: [2]^int
	_ = a == nil
	_ = nil != a
}
