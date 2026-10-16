package main
import "core:fmt"
VALUE::3
main::proc(){fmt.println(#config(LIMIT,7),#defined(VALUE),#defined(MISSING))}
