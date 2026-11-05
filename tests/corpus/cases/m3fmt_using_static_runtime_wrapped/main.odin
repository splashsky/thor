#+feature using-stmt
package main

f :: proc(using s: ($T)) {
	@(static) a: (T) = ({(x)})
	_ = (a)
}
main :: proc() {(f)((struct {x: (int)}{(3)}))}
