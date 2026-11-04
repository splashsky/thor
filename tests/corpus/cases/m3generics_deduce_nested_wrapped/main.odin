package main

slice :: (proc(x: []$T) -> T {return x[0]})
pointer :: (proc(x: ^$T) -> T {return x^})

main :: proc() {
	items := [?]u8{1, 2}
	a: u8 = (slice)((items[:]))
	value := i16(2)
	b: i16 = (pointer)((&value))
	_, _ = a, b
}
