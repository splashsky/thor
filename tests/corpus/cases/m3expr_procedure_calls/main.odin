package p

f :: proc "contextless" (x: i32) -> i32 { return x }
named :: proc "contextless" (x: i32, y: bool) -> i32 { return x if y else 0 }
g :: proc "contextless" () -> i32 { return 42 }
c :: proc "c" () -> i32 { return 1 }
v :: proc "contextless" () {}
use :: proc(x: i32, flag: bool) {
	_ = f(x)
	_ = f(42)
	_ = named(y = flag, x = x)
	_ = named(x, y = flag)
	_ = g()
	_ = c()
	v()
}
