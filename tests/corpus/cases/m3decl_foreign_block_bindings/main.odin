package p

foreign import lib "system:c"
foreign lib {
	x, y: int
	ext :: proc() ---
}
when true {
	foreign lib { from_when: int }
}
#assert(type_of(from_when) == int)
