package main
import "core:fmt"
main::proc(){n:=5;code:=0;#unroll(2) for i in 0..<n {code=code*10+i};fmt.println(code)}
