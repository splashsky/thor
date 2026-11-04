package main

E :: enum i32 { A = -4, B = 7 }

#assert(min((E.A), (E.B)) == E.A)
#assert(max((E.A), (E.B)) == E.B)

f :: proc(a, b: E) -> E {
	_ = max((a), (b))
	_ = clamp((a), (a), (b))
	return min((a), (b))
}

main :: proc() {}
