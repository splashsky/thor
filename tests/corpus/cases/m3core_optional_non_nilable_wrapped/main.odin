package main

U :: union #no_nil {int, string}
S :: struct {x: int}
D :: distinct S

use_u :: proc(s: U) -> U {(s) or_return; return s}
use_s :: proc(s: S) -> S {(s) or_return; return s}
use_d :: proc(s: D) -> D {(s) or_return; return s}
main :: proc() {}
