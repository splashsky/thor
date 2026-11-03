package p

Inner :: struct {x: u32}
Outer :: struct {using inner: Inner}
Indirect :: struct {using p: ^Inner}
Vector :: struct {using vec: [4]u16}

produce :: proc() -> Outer {return {}}
indirect :: proc() -> Indirect {return {}}
f :: proc() {
	value: Outer
	value.x = 1
	v: Vector
	v.g = 2
	_ = produce().x
	_ = &indirect().x
}
