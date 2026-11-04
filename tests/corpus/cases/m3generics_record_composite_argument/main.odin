package p

Node :: struct(T: typeid) {value: T, next: ^Node(T)}
a :: Node([]int)
b :: (Node)(([]int))
#assert(a == b)
