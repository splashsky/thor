package main

import "base:intrinsics"

stop :: proc "contextless" () -> ! {
	unreachable()
}

stop_with_tuple :: proc "contextless" (value: int, flag: bool) -> ! {
	unreachable()
}

pair :: proc() -> (int, bool) {
	return 1, true
}

via_builtin :: proc() -> int {
	unreachable()
}

via_intrinsic :: proc() -> int {
	intrinsics.trap()
}

via_procedure :: proc() -> int {
	stop()
}

wrapped_procedure :: proc() -> int {
	(stop)()
}

wrapped_builtin :: proc() -> int {
	(unreachable())
}

wrapped_builtin_callee :: proc() -> int {
	(unreachable)()
}

via_tuple :: proc() -> int {
	stop_with_tuple(pair())
}

main :: proc() {}
