package main

work :: (#force_inline (proc() {}))

main :: proc() {
	(work)()
}
