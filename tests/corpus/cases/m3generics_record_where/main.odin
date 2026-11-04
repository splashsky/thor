package p

Buffer :: struct(T: typeid, N: int) where N > 0, (N < 5) {data: [N]T}

#assert(Buffer(i32, 3) == (Buffer)(i32, (1 + 2)))
#assert(Buffer(i32, 3) != Buffer(i32, 4))
#assert(size_of(Buffer(i32, 3)) == 12)
