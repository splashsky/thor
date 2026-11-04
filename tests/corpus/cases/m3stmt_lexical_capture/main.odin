package p

main :: proc() {
	outer := 1
	_ = proc() {_ = outer}
	inner :: proc() {_ = outer}
	_ = inner
	_ = outer
}
