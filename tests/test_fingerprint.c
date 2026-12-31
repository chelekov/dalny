#include "../src/Fingerprint.h"

#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void)
{
	unsigned char digest[DALNY_SHA256_DIGEST_LEN];
	for (unsigned int i = 0; i < DALNY_SHA256_DIGEST_LEN; i++)
		digest[i] = (unsigned char)(0xb6 + i);

	char fp[DALNY_SHA256_FP_BUFSIZE];
	memset(fp, 'X', sizeof(fp));
	dalny_format_sha256_fingerprint(digest, fp);

	assert(strlen(fp) == 95);
	assert(strncmp(fp, "b6:b7:b8:b9:", 12) == 0);
	assert(fp[95] == '\0');

	/* Exact match (case and colon insensitive). */
	assert(dalny_fingerprints_match(fp, fp) == 1);
	assert(dalny_fingerprints_match("B6:B7:B8", "b6b7b8") == 1);
	assert(dalny_fingerprints_match("b6", fp) == 0);

	/* Migration of truncated fingerprint from v1.0.17 ("b6") to full 95-char fingerprint. */
	assert(dalny_fingerprint_should_migrate("b6", fp) == 1);
	assert(dalny_fingerprint_should_migrate("B6:B7", fp) == 1);
	assert(dalny_fingerprint_should_migrate("b5", fp) == 0);
	assert(dalny_fingerprint_should_migrate("", fp) == 0);
	assert(dalny_fingerprint_should_migrate(fp, fp) == 0);
	assert(dalny_fingerprint_should_migrate("b6", "b6:b7") == 0);
	assert(dalny_fingerprint_should_migrate("zz", fp) == 0);

	puts("test_fingerprint ok");
	return 0;
}
