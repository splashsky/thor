package p

import "base:intrinsics"

f :: proc(value: string) {
    _ = intrinsics.is_package_imported((42))
    _ = intrinsics.is_package_imported((value))
}
