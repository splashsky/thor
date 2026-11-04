package p

Pair :: struct(T, U: typeid) {first: T, second: U}
Split :: struct(T: typeid, U: typeid) {first: T, second: U}
Dollar :: (struct($T: typeid, $U: typeid) {first: T, second: U})

#assert(Pair(i32, u64) == Pair(i32, u64))
#assert(Pair(i32, u64) == (Pair)((i32), (u64)))
#assert(Pair(i32, u64) == (Pair when true else Pair)(i32, u64))
#assert(Split(i32, u64) == (auto_cast Split)(i32, u64))
#assert(Pair(i32, u64) != Pair(u64, i32))
#assert(Split(i32, u64) == Split(i32, u64))
#assert(Dollar(i32, u64) == Dollar(i32, u64))
