package main
import intrinsics "base:intrinsics"
main :: proc() {
	x: i32
	_ = intrinsics.atomic_load_explicit(&x, .Acquire)
}
