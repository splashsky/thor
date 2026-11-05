package main

import "base:intrinsics"

main :: proc() {
	n: i32
	b: bool
	_ = intrinsics.atomic_add_explicit(&n, 1, .Relaxed)
	_ = intrinsics.atomic_sub_explicit(&n, 1, .Consume)
	_ = intrinsics.atomic_and_explicit(&n, 1, .Acquire)
	_ = intrinsics.atomic_nand_explicit(&n, 1, .Release)
	_ = intrinsics.atomic_or_explicit(&n, 1, .Acq_Rel)
	_ = intrinsics.atomic_xor_explicit(&n, 1, .Seq_Cst)
	_ = intrinsics.atomic_and_explicit(&b, true, .Relaxed)
}
