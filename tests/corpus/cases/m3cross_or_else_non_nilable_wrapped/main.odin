package main

Status :: struct {value: int}
Blocked :: union #no_nil {int, string}
pair_s :: proc(s: Status) -> (int, Status) {return 1, s}
pair_u :: proc(s: Blocked) -> (int, Blocked) {return 1, s}
main :: proc() {
	_ = (pair_s({})) or_else (7)
	_ = (pair_u(0)) or_else (7)
}
