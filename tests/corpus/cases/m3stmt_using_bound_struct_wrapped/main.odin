#+feature using-stmt
package m3stmt_using_bound_struct_wrapped

Record :: struct {x: int}

use :: proc(s: $T) {
	using (s)
	_ = (x)
}

main :: proc() {
	use((Record{}))
}
