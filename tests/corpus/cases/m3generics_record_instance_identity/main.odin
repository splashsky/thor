package p

Box :: struct(T: typeid, N: int) {data: [N]T}
Other :: struct(T: typeid, N: int) {data: [N]T}
Choice :: union(T: typeid) {T, string}
Alias :: int
Distinct :: distinct int

#assert(Box(int, 2) == Box(Alias, 1 + 1))
#assert(Box(int, 2) != Box(int, 3))
#assert(Box(int, 2) != Box(Distinct, 2))
#assert(Box(int, 2) != Other(int, 2))
#assert(Choice(int) == Choice(Alias))
#assert(Choice(int) != Choice(Distinct))
