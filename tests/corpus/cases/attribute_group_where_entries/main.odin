package main
@(custom = proc(x: $T) where T == int, T != string {
	_=x
}, other = 17)
x: int = 3
main :: proc() {}
