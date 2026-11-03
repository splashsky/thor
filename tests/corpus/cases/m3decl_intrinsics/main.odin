package intrinsic_aliases

import "base:intrinsics"

copy :: intrinsics.mem_copy
copy_disjoint :: intrinsics.mem_copy_non_overlapping
zero :: intrinsics.mem_zero
trap :: intrinsics.trap
byte_swap :: intrinsics.byte_swap
load :: intrinsics.unaligned_load
store :: intrinsics.unaligned_store
vector_add :: intrinsics.simd_add
target_feature :: intrinsics.has_target_feature
