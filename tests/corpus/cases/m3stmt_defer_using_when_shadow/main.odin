#+feature using-stmt
package m3stmt_defer_using_when_shadow

use :: proc(s: $T) {
	x :: 1 == 1
	{
		defer using s
		when x {
			_ = 1
		}
	}
}

main :: proc() {
	use(struct {x: int}{})
}
