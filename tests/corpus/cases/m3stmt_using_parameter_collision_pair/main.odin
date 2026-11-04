#+feature using-stmt
package m3stmt_using_parameter_collision_pair

use :: proc(using a: $T, using b: T) {
	_ = x
}

main :: proc() {
	use(struct {x: int}{}, struct {x: int}{})
}
