package p

when ODIN_DEFAULT_TO_NIL_ALLOCATOR { nil_value :: true } else { nil_value :: false }
when (ODIN_DEFAULT_TO_NIL_ALLOCATOR) { wrapped_nil :: true } else { wrapped_nil :: false }
when ODIN_DEFAULT_TO_PANIC_ALLOCATOR { panic_value :: true } else { panic_value :: false }
when (ODIN_DEFAULT_TO_PANIC_ALLOCATOR) { wrapped_panic :: true } else { wrapped_panic :: false }
#assert(!nil_value && !wrapped_nil && !panic_value && !wrapped_panic)
