#+feature using-stmt
package main

f :: proc(using s: ($T)) {
	@(static, rodata) a: (T) = ({(1)})
	(a) = ({(2)})
	_ = (a)
	_ = (x)
}
main :: proc() {(f)((struct {x: (int)}{(3)}))}
