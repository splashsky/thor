package main
import "core:fmt"
main::proc(){fmt.println(#line,#procedure,#location().line,len(#file)>0,len(#directory)>0)}
