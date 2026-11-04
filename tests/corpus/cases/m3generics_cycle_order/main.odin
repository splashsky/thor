package p

Bad :: struct(T: typeid, N: i8) {value: Bad(T, N)}
Wrapped :: struct(T: typeid) {value: (Wrapped)(T)}
Zero :: struct(T: typeid) {value: [0]Zero(T)}

a :: Bad(int, -1)
b :: (Wrapped)((int))
c :: Zero(int)
