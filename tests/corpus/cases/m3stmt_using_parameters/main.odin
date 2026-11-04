#+feature using-stmt
package m3stmt_using_parameters

use :: proc(using s: $T) {
	_ = x
}

use_pointer :: proc(using s: ^$T) {
	x = 1
}

main :: proc() {
	record := struct {x: int}{}
	use(record)
	use_pointer(&record)
}
