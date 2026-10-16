package main
import "core:fmt"
@cold
@require_results
f::proc()->int{return 7}
main::proc(){fmt.println(f())}
