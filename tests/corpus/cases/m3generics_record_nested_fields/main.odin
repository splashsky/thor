package p

Named :: distinct u8
Box :: struct(T: typeid) {value: ^T, extra: Named}

#assert(offset_of(Box(i32), extra) == size_of(rawptr))
