package main

import "child"

Broken :: 1 / 0
main :: proc() {
	_ = child.Value
	1
}
