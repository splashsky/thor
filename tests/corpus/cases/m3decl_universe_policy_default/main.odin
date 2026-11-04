package p

#assert(!ODIN_DEBUG && !ODIN_DISABLE_ASSERT)
#assert(!ODIN_NO_BOUNDS_CHECK && !ODIN_NO_TYPE_ASSERT)
#assert(!ODIN_NO_CRT && ODIN_USE_SEPARATE_MODULES)
#assert(!ODIN_TEST && !ODIN_FOREIGN_ERROR_PROCEDURES)
#assert(!ODIN_VALGRIND_SUPPORT)
when !ODIN_TEST { Selected :: true } else { Selected :: false }
when (!ODIN_TEST) { Wrapped :: true } else { Wrapped :: false }
#assert(Selected && Wrapped)
