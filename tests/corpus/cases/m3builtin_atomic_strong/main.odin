package main
import intrinsics "base:intrinsics"
main :: proc() {
	x: i32
	_, _ = intrinsics.atomic_compare_exchange_strong_explicit(&x, 1, 2, .Release, .Relaxed)
}
