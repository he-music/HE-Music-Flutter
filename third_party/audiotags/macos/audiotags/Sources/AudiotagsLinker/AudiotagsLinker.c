#include "AudiotagsLinker.h"
#include <stdbool.h>
#include <stdint.h>

// The native ABI of flutter_rust_bridge 2.7.0 used by audiotags.
typedef struct DartCObject DartCObject;
typedef struct DartHandle DartHandle;
typedef struct {
    uint8_t *ptr;
    int32_t len;
} WireSyncSse;

void frb_dart_fn_deliver_output(int32_t call_id, uint8_t *ptr, int32_t vec_len, int32_t data_len);
const void *frb_dart_opaque_dart2rust_encode(DartHandle *handle, int64_t port);
void frb_dart_opaque_drop_thread_box_persistent_handle(uintptr_t ptr);
DartHandle *frb_dart_opaque_rust2dart_decode(uintptr_t ptr);
void frb_free_wire_sync_rust2dart_dco(DartCObject *value);
void frb_free_wire_sync_rust2dart_sse(WireSyncSse value);
int32_t frb_get_rust_content_hash(void);
intptr_t frb_init_frb_dart_api_dl(void *obj);
void frb_pde_ffi_dispatcher_primary(int32_t func_id, int64_t port, uint8_t *ptr, int32_t vec_len, int32_t data_len);
WireSyncSse frb_pde_ffi_dispatcher_sync(int32_t func_id, uint8_t *ptr, int32_t vec_len, int32_t data_len);
void frb_rust_vec_u8_free(uint8_t *ptr, int32_t len);
uint8_t *frb_rust_vec_u8_new(int32_t len);
uint8_t *frb_rust_vec_u8_resize(uint8_t *ptr, int32_t old_len, int32_t new_len);
void store_dart_post_cobject(bool (*post)(int64_t port, DartCObject *message));

// Dart looks up the bridge by name at runtime. Keep native references in Release builds.
void audiotags_link_rust(void) {
    const void *volatile bridge_symbols[] = {
        (const void *)frb_dart_fn_deliver_output,
        (const void *)frb_dart_opaque_dart2rust_encode,
        (const void *)frb_dart_opaque_drop_thread_box_persistent_handle,
        (const void *)frb_dart_opaque_rust2dart_decode,
        (const void *)frb_free_wire_sync_rust2dart_dco,
        (const void *)frb_free_wire_sync_rust2dart_sse,
        (const void *)frb_get_rust_content_hash,
        (const void *)frb_init_frb_dart_api_dl,
        (const void *)frb_pde_ffi_dispatcher_primary,
        (const void *)frb_pde_ffi_dispatcher_sync,
        (const void *)frb_rust_vec_u8_free,
        (const void *)frb_rust_vec_u8_new,
        (const void *)frb_rust_vec_u8_resize,
        (const void *)store_dart_post_cobject,
    };
    (void)bridge_symbols;
}
