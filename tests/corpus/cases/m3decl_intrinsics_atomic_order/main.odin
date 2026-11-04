package p

import intrinsics "base:intrinsics"

Order :: intrinsics.Atomic_Memory_Order
#assert(size_of(Order) == size_of(int))
#assert(int(Order.Relaxed) == 0)
#assert(int(Order.Consume) == 1)
#assert(int(Order.Acquire) == 2)
#assert(int(Order.Release) == 3)
#assert(int(Order.Acq_Rel) == 4)
#assert(int(Order.Seq_Cst) == 5)
