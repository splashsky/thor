package main

U :: union {int, string}
Shared :: union #shared_nil {^int, [^]int}
Dynamic :: distinct [dynamic]int
Alias :: U

pair_u :: proc(s: U) -> (int, U) {return 1, s}
pair_d :: proc(s: Dynamic) -> (int, Dynamic) {return 1, s}
use_u :: proc(s: U) -> U {(s) or_return; return s}
use_d :: proc(s: Dynamic) -> Dynamic {(s) or_return; return s}
use_shared :: proc(s: Shared) -> Shared {(s) or_return; return s}
use_alias :: proc(s: Alias) -> Alias {(s) or_return; return s}
nil_values :: proc() {a: U = (nil); b: Dynamic = (nil); _ = a; _ = b}
use_else :: proc(u: U, d: Dynamic) {
	_ = (pair_u(u)) or_else (7)
	_ = (pair_d(d)) or_else (7)
}
use_branch :: proc(u: U, d: Dynamic) {
	for {
		(u) or_break
		(d) or_continue
	}
}
main :: proc() {}
