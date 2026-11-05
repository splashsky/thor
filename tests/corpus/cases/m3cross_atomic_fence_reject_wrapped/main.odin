package main
import intrinsics "base:intrinsics"
main :: proc() {
	(intrinsics.atomic_thread_fence)((.Relaxed))
	(intrinsics.atomic_signal_fence)((.Consume))
	(intrinsics.atomic_thread_fence)((intrinsics.Atomic_Memory_Order(6)))
	x: intrinsics.Atomic_Memory_Order
	(intrinsics.atomic_signal_fence)((x))
}
