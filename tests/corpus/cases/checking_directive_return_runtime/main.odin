package main
import "core:fmt"
f::proc()->int{#bounds_check return 7}
main::proc(){fmt.println(f())}
