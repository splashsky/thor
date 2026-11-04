package m3stmt_no_value_call

f :: proc "contextless" () {}

main :: proc() {
	f()
	(f())
	_ = 1
}
