package main

P :: struct {f: proc(int, int) -> (int, bool)}
p: P
g :: proc() -> int {return 1}

bad :: proc() -> (int, string) {
	return p . f( 1 , g() )
}

main :: proc() {}
