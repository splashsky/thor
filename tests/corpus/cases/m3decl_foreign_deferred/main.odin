package p

foreign {
    done :: proc() ---
    @(deferred_none=done) start :: proc() -> int ---
    finish :: proc(^int) ---
    @(deferred_in_by_ptr=finish) process :: proc(x: int) ---
}
