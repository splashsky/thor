package p

import "base:runtime"
work :: (proc(x: ($T)) -> (res: (T), err: (runtime.Allocator_Error)) #optional_allocator_error {return})
