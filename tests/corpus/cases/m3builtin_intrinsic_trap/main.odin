package main

import "base:intrinsics"

Trap :: intrinsics.trap

stop :: proc() {
	Trap()
}

main :: proc() {}
