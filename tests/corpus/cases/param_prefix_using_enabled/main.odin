#+feature using-stmt
package main
S :: struct {x: int}
f :: proc(#by_ptr using s: S) -> int {return x}
main :: proc() {_ = f(S{3})}
