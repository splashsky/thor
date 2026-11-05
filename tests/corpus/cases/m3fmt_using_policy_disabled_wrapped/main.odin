#+feature using-stmt !using-stmt
package main

f :: proc(using s: ($T)) {a: (T) = ({(1)}); _ = (a); _ = (x)}
main :: proc() {(f)((struct {x: (int)}{(3)}))}
