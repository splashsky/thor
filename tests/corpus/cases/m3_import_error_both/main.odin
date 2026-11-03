package main
import "child"
p :: proc() { _ = missing_main; _ = child.value }
