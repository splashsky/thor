package main
import "child"
main_error :: proc() { _ = missing_main; _ = child.good }
