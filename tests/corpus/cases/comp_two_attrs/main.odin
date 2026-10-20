package main

@cold @private f :: proc(x: int) -> int {
	return x + 1
}

main :: proc() {
	y := f(41)
	_ = y
}
