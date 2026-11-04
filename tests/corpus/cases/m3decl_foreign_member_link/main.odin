package p

foreign {
    @(link_name="1bad") bad :: proc() ---
    @(link_name="x", link_prefix="pre_") conflict: int
}
