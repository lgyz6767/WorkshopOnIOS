// wsi_shims.h
// Minimal C helpers for zlib / LZMA / zstd used by the Swift core.
#ifndef WSI_SHIMS_H
#define WSI_SHIMS_H

#include <stddef.h>
#include <stdint.h>

// Raw deflate (windowBits = -15). Returns 0 on success, non-zero on failure.
int wsi_inflate_raw(const void *src, size_t srcLen, void *dst, size_t dstLen, size_t *outLen);

// gzip container (windowBits = 15 + 32). Returns 0 on success.
int wsi_inflate_gzip(const void *src, size_t srcLen, void *dst, size_t dstLen, size_t *outLen);

// zstd decompression. Returns decompressed size, or (size_t)-1 on error.
size_t wsi_zstd_decompress(const void *src, size_t srcLen, void *dst, size_t dstLen);

// Raw LZMA1 decode with 5-byte properties (VZip layout). Returns 0 on success.
int wsi_lzma_decode(const uint8_t *propData, unsigned propSize, const void *src, size_t srcLen, void *dst, size_t dstLen, size_t *outLen);

// AES helpers for platforms without CommonCrypto (Linux verification build).
// Both return the number of output bytes, or -1 on failure.
int wsi_aes_ecb_decrypt(const uint8_t *key, int keyLen, const uint8_t *src, size_t srcLen, uint8_t *dst);
int wsi_aes_cbc_decrypt_pkcs7(const uint8_t *key, int keyLen, const uint8_t *iv, const uint8_t *src, size_t srcLen, uint8_t *dst);

#endif
