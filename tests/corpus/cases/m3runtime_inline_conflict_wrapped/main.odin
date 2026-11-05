package main

work :: (#force_no_inline (proc() {}))

main :: proc() {
	#force_inline (work)()
}
