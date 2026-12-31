#ifndef DALNY_FINGERPRINT_H
#define DALNY_FINGERPRINT_H

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#define DALNY_SHA256_DIGEST_LEN 32
/* 32 bytes * 2 hex chars + 31 colons + NUL = 96 bytes (string length 95). */
#define DALNY_SHA256_FP_BUFSIZE 96

void dalny_format_sha256_fingerprint(const unsigned char digest[DALNY_SHA256_DIGEST_LEN],
                                     char out[DALNY_SHA256_FP_BUFSIZE]);
int dalny_fingerprints_match(const char* stored, const char* presented);
int dalny_fingerprint_should_migrate(const char* stored, const char* presented);

#ifdef __cplusplus
}
#endif

#endif
