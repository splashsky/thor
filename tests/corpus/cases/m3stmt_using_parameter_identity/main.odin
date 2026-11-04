#+feature using-stmt
package m3stmt_using_parameter_identity

Record :: struct {x: int}

first :: proc(using s: Record) {_ = x}
second :: proc(s: Record) {}

#assert(type_of(first) == type_of(second))

main :: proc() {}
