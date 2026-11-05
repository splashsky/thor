#+feature using-stmt
package main

f :: proc(using s: ($T)) {
	a: (T) = ({(1)})
	(x) = (1)
	_ = (a)
}
main :: proc() {(f)((struct {x: (int)}{(3)}))}
