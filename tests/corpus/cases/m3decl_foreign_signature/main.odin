package p

@(default_calling_convention="contextless") foreign {
    first :: proc(x: int) -> int ---
    second :: proc "odin" () ---
}
