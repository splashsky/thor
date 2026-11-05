package main

when (true) {
	Kind :: enum {First, Second}
	value: (Kind)
	active := (true)
	when (true) { nested: (int) }
} else {
	value: Missing
}

main :: proc() {
	assert((value) == .First && (active) && (nested) == 0)
}
