#include <limits.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* Thin CLI trampoline inside Dalny.app/Contents/MacOS/dalny.
 * Execs the sibling Dalny binary so Keychain access uses the main app's
 * code signature and designated requirement without extra prompts. */
int main(int argc, char* argv[])
{
	char raw[PATH_MAX];
	uint32_t size = (uint32_t)sizeof(raw);
	if (_NSGetExecutablePath(raw, &size) != 0)
	{
		fprintf(stderr, "dalny: failed to locate executable\n");
		return 1;
	}
	char resolved[PATH_MAX];
	if (!realpath(raw, resolved))
	{
		fprintf(stderr, "dalny: failed to resolve executable path\n");
		return 1;
	}
	char* slash = strrchr(resolved, '/');
	if (!slash)
	{
		fprintf(stderr, "dalny: unexpected executable path\n");
		return 1;
	}
	size_t dirLen = (size_t)(slash - resolved);
	char target[PATH_MAX];
	if (dirLen + sizeof("/Dalny") > sizeof(target))
	{
		fprintf(stderr, "dalny: path too long\n");
		return 1;
	}
	memcpy(target, resolved, dirLen);
	memcpy(target + dirLen, "/Dalny", sizeof("/Dalny"));

	char** next = (char**)calloc((size_t)argc + 2, sizeof(char*));
	if (!next)
		return 1;
	next[0] = target;
	if (argc <= 1)
	{
		next[1] = "--help";
		next[2] = NULL;
	}
	else
	{
		for (int i = 1; i < argc; i++)
			next[i] = argv[i];
		next[argc] = NULL;
	}
	execv(target, next);
	perror("dalny: execv");
	free(next);
	return 1;
}
