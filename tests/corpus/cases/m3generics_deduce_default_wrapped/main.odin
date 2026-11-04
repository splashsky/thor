package main
id :: (proc(x: $T) -> T { return x })
main :: proc() {
	#assert(type_of((id)((1))) == int)
	#assert(type_of((id)((1.0))) == f64)
	#assert(type_of((id)(("x"))) == string)
	#assert(type_of((id)(('x'))) == rune)
}
