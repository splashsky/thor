package main

import intrinsics "base:intrinsics"

main :: proc() {
	s := "hello"
	_ = (intrinsics.constant_utf16_cstring((s)))
}
