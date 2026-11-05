package main

import "base:intrinsics"

main :: proc() {
	n: u32be
	_ = (intrinsics.atomic_or_explicit((&n), (1), (.Seq_Cst)))
}
