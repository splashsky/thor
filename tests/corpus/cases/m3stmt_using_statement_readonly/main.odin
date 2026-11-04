#+feature using-stmt
package m3stmt_using_statement_readonly

use :: proc(s: $T) {
	using s
	x = 1
}

main :: proc() {
	use(struct {x: int}{})
}
