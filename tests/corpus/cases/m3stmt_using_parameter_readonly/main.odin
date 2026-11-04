#+feature using-stmt
package m3stmt_using_parameter_readonly

use :: proc(using s: $T) {
	x = 1
}

main :: proc() {
	use(struct {x: int}{})
}
