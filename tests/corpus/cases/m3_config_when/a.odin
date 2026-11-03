package main
when #config(M3_ENABLED, false) { value :: 42 } else { value :: 0 }
