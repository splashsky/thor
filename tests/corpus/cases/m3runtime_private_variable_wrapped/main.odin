package main

when (true) {
	@(private = "file")
	value: (int)
}

main :: proc() {
	(value) = (3)
	assert((value) == (3))
}
