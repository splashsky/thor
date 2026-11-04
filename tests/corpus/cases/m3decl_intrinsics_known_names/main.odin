package p

import "base:intrinsics"

check :: proc(value: ^int) {
	_ = intrinsics.atomic_add(value, 1)
	intrinsics.debug_trap()
}
