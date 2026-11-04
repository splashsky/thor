package main

Flag :: distinct bool

main :: proc() {
	value: any = int(7)
	result: int
	ok: Flag
	result, ok = value.(int)
	_, _ = result, ok
}
