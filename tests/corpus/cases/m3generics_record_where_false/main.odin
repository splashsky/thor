package p

Bare :: struct(T: typeid, N: i8) where N>0 {value: T}
Wrapped :: struct(T: typeid, N: i8) where (N > 0) {value: T}

a :: Bare(i32, -1)
b :: (Wrapped)(i32, (-1))
