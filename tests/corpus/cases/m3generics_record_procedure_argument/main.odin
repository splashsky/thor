package p

Node :: struct(T: typeid) {value: T, next: ^Node(T)}
a :: Node(proc(first: int))
b :: (Node)((proc(second: int)))
#assert(a == b)
