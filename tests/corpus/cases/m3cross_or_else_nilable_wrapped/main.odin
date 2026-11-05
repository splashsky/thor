package main

Status :: union {int, string}
Dynamic :: distinct [dynamic]int
pair_s :: proc(s: Status) -> (int, Status) {return 1, s}
pair_d :: proc(s: Dynamic) -> (int, Dynamic) {return 1, s}
main :: proc() {
	_ = (pair_s(nil)) or_else (7)
	_ = (pair_d(nil)) or_else (7)
}
