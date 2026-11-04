package p

Maybe :: union($T: typeid) {T, bool}
Box :: struct($T: typeid) {value: T}

union_value :: proc(value: Maybe(int)) -> (int, int) {return value}
struct_value :: proc(value: Box(int)) -> (int, int) {return (value)}

main :: proc() {}
