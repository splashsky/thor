#+feature using-stmt
package p

f :: proc(s: struct {x: int}) {
	using (s)
	when (true) {_ = (x)}
}

main :: proc() {}
