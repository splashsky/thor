package main
import local "child"
import local "other"
#assert(local.value == 42)
