package main

import "base:intrinsics"

main :: proc() {
	i: (i64)
	b: (bool)
	f: (f32)
	s: (string)
	(intrinsics.volatile_store)((&i), ("wrong"))
	(intrinsics.volatile_store)((&b), (0))
	(intrinsics.volatile_store)((&f), (true))
	(intrinsics.volatile_store)((&s), (0))
}
