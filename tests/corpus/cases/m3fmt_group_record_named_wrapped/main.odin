package main
Pair :: (struct($T, $U: typeid) { first: (T), second: (U) })
one :: proc(q: (^(($Q/Pair(U=($U), T=($T))))), value: (U)) {}
many :: proc(q: (^(($Q/Pair(U=($U), T=($T))))), values: ..(U)) {}
push :: proc{one, many}
main :: proc() {}
