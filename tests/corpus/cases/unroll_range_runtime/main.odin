package main
import "core:fmt"
main::proc(){code:=0;#unroll for i in 1..=3 {code=code*10+i};fmt.println(code)}
