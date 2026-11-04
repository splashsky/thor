package p

Box :: struct(T: typeid) {value: T}

#assert(size_of(Box(i32)) == size_of(i32))
#assert(size_of(Box(u64)) == size_of(u64))
