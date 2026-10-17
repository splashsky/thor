package main

identity :: proc(x: $T) -> T {
	return x
}

mixn :: proc(x: $T) -> $E {
	return cast($E)0
}

main :: proc() {
	_ = mixn
}
