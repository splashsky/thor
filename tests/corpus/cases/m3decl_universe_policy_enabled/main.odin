package p

#assert(ODIN_DEBUG && ODIN_DISABLE_ASSERT)
#assert(ODIN_NO_BOUNDS_CHECK && ODIN_NO_TYPE_ASSERT)
when ODIN_DEBUG { Selected :: true } else { Selected :: false }
when (ODIN_DEBUG) { Wrapped :: true } else { Wrapped :: false }
#assert(Selected && Wrapped)
