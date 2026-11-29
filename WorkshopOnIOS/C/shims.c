// shims.c
#include "shims.h"
#include "zstd.h"
#include "../CLzma/LzmaDec.h"
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

int wsi_inflate_raw(const void *src, size_t srcLen, void *dst, size_t dstLen, size_t *outLen) {
    z_stream strm;
    memset(&strm, 0, sizeof(strm));
    if (inflateInit2(&strm, -15) != Z_OK) {
        return -1;
    }
    strm.next_in = (Bytef *)src;
    strm.avail_in = (uInt)srcLen;
    strm.next_out = (Bytef *)dst;
    strm.avail_out = (uInt)dstLen;
    int rc = inflate(&strm, Z_FINISH);
    if (rc != Z_STREAM_END) {
        inflateEnd(&strm);
        return rc == Z_OK ? -2 : rc;
    }
    if (outLen) {
        *outLen = (size_t)strm.total_out;
    }
    inflateEnd(&strm);
    return 0;
}

int wsi_inflate_gzip(const void *src, size_t srcLen, void *dst, size_t dstLen, size_t *outLen) {
    z_stream strm;
    memset(&strm, 0, sizeof(strm));
    if (inflateInit2(&strm, 15 + 32) != Z_OK) {
        return -1;
    }
    strm.next_in = (Bytef *)src;
    strm.avail_in = (uInt)srcLen;
    strm.next_out = (Bytef *)dst;
    strm.avail_out = (uInt)dstLen;
    int rc = inflate(&strm, Z_FINISH);
    if (rc != Z_STREAM_END) {
        inflateEnd(&strm);
        return rc == Z_OK ? -2 : rc;
    }
    if (outLen) {
        *outLen = (size_t)strm.total_out;
    }
    inflateEnd(&strm);
    return 0;
}

size_t wsi_zstd_decompress(const void *src, size_t srcLen, void *dst, size_t dstLen) {
    size_t rc = ZSTD_decompress(dst, dstLen, src, srcLen);
    if (ZSTD_isError(rc)) {
        return (size_t)-1;
    }
    return rc;
}

static void *wsi_alloc(ISzAllocPtr p, size_t size) {
    (void)p;
    return malloc(size);
}

static void wsi_free(ISzAllocPtr p, void *address) {
    (void)p;
    free(address);
}

static const ISzAlloc wsi_lzma_alloc = { wsi_alloc, wsi_free };

int wsi_lzma_decode(const uint8_t *propData, unsigned propSize, const void *src, size_t srcLen,
                    void *dst, size_t dstLen, size_t *outLen) {
    CLzmaProps props;
    if (LzmaProps_Decode(&props, propData, propSize) != SZ_OK) {
        return -1;
    }
    SizeT destLen = dstLen;
    SizeT sourceLen = srcLen;
    ELzmaStatus status;
    SRes rc = LzmaDecode((Byte *)dst, &destLen, (const Byte *)src, &sourceLen,
                         propData, propSize, LZMA_FINISH_END, &status, &wsi_lzma_alloc);
    if (rc != SZ_OK) {
        return rc;
    }
    if (outLen) {
        *outLen = (size_t)destLen;
    }
    return 0;
}

#if !defined(__APPLE__)
#include <openssl/evp.h>
#include <string.h>

static int wsi_aes_run(int encrypt, int ecb, const uint8_t *key, int keyLen,
                       const uint8_t *iv, const uint8_t *src, size_t srcLen,
                       uint8_t *dst) {
    const EVP_CIPHER *cipher = NULL;
    if (ecb) {
        switch (keyLen) {
        case 16: cipher = EVP_aes_128_ecb(); break;
        case 24: cipher = EVP_aes_192_ecb(); break;
        case 32: cipher = EVP_aes_256_ecb(); break;
        default: return -1;
        }
    } else {
        switch (keyLen) {
        case 16: cipher = EVP_aes_128_cbc(); break;
        case 24: cipher = EVP_aes_192_cbc(); break;
        case 32: cipher = EVP_aes_256_cbc(); break;
        default: return -1;
        }
    }
    EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
    if (ctx == NULL) return -1;
    int outLen = 0;
    int total = 0;
    if (EVP_CipherInit_ex(ctx, cipher, NULL, key, iv, encrypt) != 1) { EVP_CIPHER_CTX_free(ctx); return -1; }
    EVP_CIPHER_CTX_set_padding(ctx, 0);
    if (EVP_CipherUpdate(ctx, dst, &outLen, src, (int)srcLen) != 1) { EVP_CIPHER_CTX_free(ctx); return -1; }
    total = outLen;
    if (EVP_CipherFinal_ex(ctx, dst + total, &outLen) != 1) { EVP_CIPHER_CTX_free(ctx); return -1; }
    total += outLen;
    EVP_CIPHER_CTX_free(ctx);
    return total;
}

int wsi_aes_ecb_decrypt(const uint8_t *key, int keyLen, const uint8_t *src, size_t srcLen, uint8_t *dst) {
    return wsi_aes_run(0, 1, key, keyLen, NULL, src, srcLen, dst);
}

int wsi_aes_cbc_decrypt_pkcs7(const uint8_t *key, int keyLen, const uint8_t *iv,
                              const uint8_t *src, size_t srcLen, uint8_t *dst) {
    int total = wsi_aes_run(0, 0, key, keyLen, iv, src, srcLen, dst);
    if (total <= 0 || total % 16 != 0) return -1;
    uint8_t pad = dst[total - 1];
    if (pad == 0 || pad > 16 || pad > (uint8_t)total) return -1;
    for (int i = 0; i < (int)pad; i++) {
        if (dst[total - 1 - i] != pad) return -1;
    }
    return total - (int)pad;
}
#else
int wsi_aes_ecb_decrypt(const uint8_t *key, int keyLen, const uint8_t *src, size_t srcLen, uint8_t *dst) {
    (void)key; (void)keyLen; (void)src; (void)srcLen; (void)dst; return -1;
}
int wsi_aes_cbc_decrypt_pkcs7(const uint8_t *key, int keyLen, const uint8_t *iv,
                              const uint8_t *src, size_t srcLen, uint8_t *dst) {
    (void)key; (void)keyLen; (void)iv; (void)src; (void)srcLen; (void)dst; return -1;
}
#endif
