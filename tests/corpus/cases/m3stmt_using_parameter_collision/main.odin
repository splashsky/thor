#+feature using-stmt
package m3stmt_using_parameter_collision

use :: proc(using s: $T, x: T) {
	_ = x
}

main :: proc() {
	use(struct {x: int}{}, struct {x: int}{})
}
