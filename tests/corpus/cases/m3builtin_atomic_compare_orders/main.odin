package main

import "base:intrinsics"

main :: proc() {
	n: i32
	_, _ = intrinsics.atomic_compare_exchange_weak_explicit(&n, 1, 2, .Relaxed, .Relaxed)
	_, _ = intrinsics.atomic_compare_exchange_weak_explicit(&n, 1, 2, .Consume, .Consume)
	_, _ = intrinsics.atomic_compare_exchange_weak_explicit(&n, 1, 2, .Acquire, .Acquire)
	_, _ = intrinsics.atomic_compare_exchange_weak_explicit(&n, 1, 2, .Release, .Relaxed)
	_, _ = intrinsics.atomic_compare_exchange_weak_explicit(&n, 1, 2, .Acq_Rel, .Acquire)
	old, ok := intrinsics.atomic_compare_exchange_weak_explicit(&n, 1, 2, .Seq_Cst, .Seq_Cst)
	#assert(type_of(old) == i32)
	#assert(type_of(ok) == bool)
}
