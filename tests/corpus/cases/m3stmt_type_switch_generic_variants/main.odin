package p

Box :: struct($T: typeid) {value: T}
U :: union {Box(int), bool}

missing :: proc(u: U) {
	switch value in u {case bool: _ = value}
}

unknown :: proc(u: U, y: int) {
	#partial switch value in u {case Box(string): _ = value}
	#partial switch value in u {case (Box(string)): _ = value}
	#partial switch value in u {case ^Box(string): _ = value}
	#partial switch value in u {case type_of(y): _ = value}
}

main :: proc() {}
