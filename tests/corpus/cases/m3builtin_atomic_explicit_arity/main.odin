package main

import "base:intrinsics"

exchange :: intrinsics.atomic_exchange_explicit
compare_exchange :: intrinsics.atomic_compare_exchange_weak_explicit

main :: proc() {
	exchange()
	compare_exchange()
}
