package main
import intrinsics "base:intrinsics"
main :: proc() {
	(intrinsics.atomic_thread_fence)((.Acquire))
	(intrinsics.atomic_thread_fence)((.Release))
	(intrinsics.atomic_thread_fence)((.Acq_Rel))
	(intrinsics.atomic_thread_fence)((.Seq_Cst))
	(intrinsics.atomic_signal_fence)((.Acquire))
	(intrinsics.atomic_signal_fence)((.Release))
	(intrinsics.atomic_signal_fence)((.Acq_Rel))
	(intrinsics.atomic_signal_fence)((.Seq_Cst))
}
