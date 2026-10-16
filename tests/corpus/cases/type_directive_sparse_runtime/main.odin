package main
import "core:fmt"
E::enum{a=1,b=3}
A::#sparse [E]int
main::proc(){a:=A{.a=7,.b=9};fmt.println(a[.a],a[.b])}
