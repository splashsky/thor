package main

import "base:runtime"

main :: proc() {
	_ = runtime.typeid_base((typeid_of((int))))
}
