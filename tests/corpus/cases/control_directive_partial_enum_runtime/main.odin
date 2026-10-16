package main
import "core:fmt"
E::enum{a,b,c}
main::proc(){a:=#partial [E]int{.a=7};fmt.println(a[.a],a[.b],a[.c])}
