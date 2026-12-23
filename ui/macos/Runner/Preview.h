// Mirrors core/src/preview.rs. Read the producer's release-store, including
// after the copy so a slow reader can discard a slot that was reused.
#include <stdatomic.h>
#include <stdbool.h>
#include <fcntl.h>
#include <stdint.h>
#include <sys/mman.h>

static inline uint64_t mp_sequence(const void *base) {
  return atomic_load_explicit((const _Atomic(uint64_t) *)((const char *)base + 32),
                              memory_order_acquire);
}

static inline bool mp_still_valid(const void *base, uint64_t before) {
  atomic_thread_fence(memory_order_seq_cst);
  return mp_sequence(base) - before < 2;
}

static inline int mp_open(const char *name) {
  return shm_open(name, O_RDONLY, 0);
}
