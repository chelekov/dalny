#include "Fingerprint.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

void dalny_format_sha256_fingerprint(const unsigned char digest[DALNY_SHA256_DIGEST_LEN],
                                     char out[DALNY_SHA256_FP_BUFSIZE])
{
	static const char hex[] = "0123456789abcdef";
	if (!digest || !out)
		return;
	size_t pos = 0;
	for (unsigned int i = 0; i < DALNY_SHA256_DIGEST_LEN; i++)
	{
		if (i > 0)
			out[pos++] = ':';
		out[pos++] = hex[(digest[i] >> 4) & 0x0f];
		out[pos++] = hex[digest[i] & 0x0f];
	}
	out[pos] = '\0';
}

static char* normalize_fingerprint(const char* fingerprint)
{
	if (!fingerprint)
		return NULL;
	size_t length = strlen(fingerprint);
	char* out = (char*)calloc(length + 1, 1);
	if (!out)
		return NULL;
	size_t j = 0;
	for (size_t i = 0; i < length; i++)
	{
		unsigned char c = (unsigned char)fingerprint[i];
		if (c == ':' || c == ' ' || c == '\t')
			continue;
		out[j++] = (char)tolower(c);
	}
	return out;
}

static int is_all_hex(const char* s)
{
	if (!s || !s[0])
		return 0;
	for (size_t i = 0; s[i]; i++)
	{
		if (!isxdigit((unsigned char)s[i]))
			return 0;
	}
	return 1;
}

int dalny_fingerprints_match(const char* stored, const char* presented)
{
	if (!stored || !stored[0] || !presented || !presented[0])
		return 0;
	char* a = normalize_fingerprint(stored);
	char* b = normalize_fingerprint(presented);
	int match = (a && b && strcmp(a, b) == 0);
	free(a);
	free(b);
	return match;
}

int dalny_fingerprint_should_migrate(const char* stored, const char* presented)
{
	if (!stored || !stored[0] || !presented || !presented[0])
		return 0;
	char* a = normalize_fingerprint(stored);
	char* b = normalize_fingerprint(presented);
	int migrate = 0;
	if (a && b)
	{
		size_t la = strlen(a);
		size_t lb = strlen(b);
		if (la > 0 && la < 64 && lb == 64 && is_all_hex(a) && is_all_hex(b) &&
		    strncmp(b, a, la) == 0)
			migrate = 1;
	}
	free(a);
	free(b);
	return migrate;
}
