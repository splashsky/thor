package main

import "base:intrinsics"

main :: proc() {
	n: i32
	#assert(type_of(intrinsics.atomic_exchange_explicit((&n), (7), (.Seq_Cst))) == i32)
}
