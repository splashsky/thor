package main
import intrinsics "base:intrinsics"
main :: proc() {
	x: i32
	intrinsics.atomic_store_explicit(&x, 7, .Acquire)
}
