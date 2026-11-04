package main

#assert(true)
#assert(true, ("ok"))
#assert(1 < 2)

Typed :: bool(true)
Distinct_Bool :: distinct bool
Checked :: #assert(Typed)
#assert(Distinct_Bool(true))

main :: proc() {
	#assert(Checked)
}
