package test

Choice :: enum {First, Second}
Node :: struct {next: ^Node}
function :: proc(value: Node) -> Choice {return .First}

main :: proc() {
    choice := Choice.First
    node: Node
    #assert(type_of(choice) == Choice)
    #assert(type_of((choice)) == Choice)
    #assert(type_of(ODIN_OS) == type_of((ODIN_OS)))
    #assert(type_of(node) == Node)
    #assert(type_of(function) == proc(Node) -> Choice)
}
