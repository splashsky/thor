package main

import intrinsics "base:intrinsics"

Flags :: bit_set[0..<7; u8]
main :: proc() {
	value: Flags
	read := (intrinsics.atomic_load_explicit((&value), (.Acquire)))
	(intrinsics.atomic_store_explicit((&value), (read), (.Release)))
	_ = (intrinsics.atomic_exchange_explicit((&value), (read), (.Seq_Cst)))
}
