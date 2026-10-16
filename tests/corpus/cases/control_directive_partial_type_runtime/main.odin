package main
import "core:fmt"
U::union{int,string}
main::proc(){u:U="text";x:=9;#partial switch v in u {case int:x=v};fmt.println(x)}
