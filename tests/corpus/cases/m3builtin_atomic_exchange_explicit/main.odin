package main

import "base:intrinsics"

main :: proc() {
	n: i32
	_ = intrinsics.atomic_exchange_explicit(&n, 7, .Relaxed)
	_ = intrinsics.atomic_exchange_explicit(&n, 7, .Consume)
	_ = intrinsics.atomic_exchange_explicit(&n, 7, .Acquire)
	_ = intrinsics.atomic_exchange_explicit(&n, 7, .Release)
	_ = intrinsics.atomic_exchange_explicit(&n, 7, .Acq_Rel)
	#assert(type_of(intrinsics.atomic_exchange_explicit(&n, 7, .Seq_Cst)) == i32)
}
