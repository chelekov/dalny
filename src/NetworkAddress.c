#define _POSIX_C_SOURCE 200112L
#include "NetworkAddress.h"

#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static void strip_host(const char* host, char* out, size_t out_size)
{
	if (!host || !out || out_size == 0)
		return;
	size_t len = strlen(host);
	while (len > 0 && isspace((unsigned char)*host))
	{
		host++;
		len--;
	}
	while (len > 0 && isspace((unsigned char)host[len - 1]))
		len--;
	if (len >= 2 && host[0] == '[' && host[len - 1] == ']')
	{
		host++;
		len -= 2;
	}
	while (len > 0 && host[len - 1] == '.')
		len--;
	if (len >= out_size)
		len = out_size - 1;
	for (size_t i = 0; i < len; i++)
		out[i] = (char)tolower((unsigned char)host[i]);
	out[len] = '\0';
}

static int ends_with(const char* str, const char* suffix)
{
	size_t slen = strlen(str);
	size_t suflen = strlen(suffix);
	if (slen <= suflen)
		return 0;
	return strcmp(str + slen - suflen, suffix) == 0;
}

int dalny_is_tailscale_host(const char* host)
{
	char clean[256];
	strip_host(host, clean, sizeof(clean));
	if (!clean[0])
		return 0;
	if (ends_with(clean, ".ts.net"))
		return 1;
	struct in_addr v4;
	if (inet_pton(AF_INET, clean, &v4) == 1)
	{
		uint32_t ip = ntohl(v4.s_addr);
		/* 100.64.0.0/10: CGNAT / Tailscale */
		return (ip & 0xFFC00000u) == 0x64400000u;
	}
	struct in6_addr v6;
	if (inet_pton(AF_INET6, clean, &v6) == 1)
	{
		/* fd7a:115c:a1e0::/48 */
		return v6.s6_addr[0] == 0xfd && v6.s6_addr[1] == 0x7a &&
		       v6.s6_addr[2] == 0x11 && v6.s6_addr[3] == 0x5c &&
		       v6.s6_addr[4] == 0xa1 && v6.s6_addr[5] == 0xe0;
	}
	return 0;
}

int dalny_is_lan_host(const char* host)
{
	char clean[256];
	strip_host(host, clean, sizeof(clean));
	if (!clean[0])
		return 0;
	if (strcmp(clean, "localhost") == 0 || ends_with(clean, ".local"))
		return 1;
	struct in_addr v4;
	if (inet_pton(AF_INET, clean, &v4) == 1)
	{
		uint32_t ip = ntohl(v4.s_addr);
		if ((ip & 0xFF000000u) == 0x0A000000u) /* 10.0.0.0/8 */
			return 1;
		if ((ip & 0xFFF00000u) == 0xAC100000u) /* 172.16.0.0/12 */
			return 1;
		if ((ip & 0xFFFF0000u) == 0xC0A80000u) /* 192.168.0.0/16 */
			return 1;
		if ((ip & 0xFF000000u) == 0x7F000000u) /* 127.0.0.0/8 */
			return 1;
		if ((ip & 0xFFFF0000u) == 0xA9FE0000u) /* 169.254.0.0/16 */
			return 1;
		return 0;
	}
	struct in6_addr v6;
	if (inet_pton(AF_INET6, clean, &v6) == 1)
	{
		if (IN6_IS_ADDR_LOOPBACK(&v6) || IN6_IS_ADDR_LINKLOCAL(&v6))
			return 1;
		if ((v6.s6_addr[0] & 0xfe) == 0xfc) /* fc00::/7 ULA */
			return 1;
		return 0;
	}
	return 0;
}

int dalny_allows_auto_direct(const char* host)
{
	return dalny_is_tailscale_host(host) || dalny_is_lan_host(host);
}

int dalny_probe_tcp(const char* host, int port, int timeout_ms)
{
	if (!host || !host[0] || port <= 0 || port > 65535)
		return 0;
	if (timeout_ms <= 0)
		timeout_ms = 3000;
	char port_str[16];
	snprintf(port_str, sizeof(port_str), "%d", port);

	struct addrinfo hints;
	memset(&hints, 0, sizeof(hints));
	hints.ai_socktype = SOCK_STREAM;
	hints.ai_family = AF_UNSPEC;

	struct addrinfo* list = NULL;
	if (getaddrinfo(host, port_str, &hints, &list) != 0 || !list)
		return 0;

	int connected = 0;
	for (struct addrinfo* ai = list; ai && !connected; ai = ai->ai_next)
	{
		int fd = socket(ai->ai_family, ai->ai_socktype, ai->ai_protocol);
		if (fd < 0)
			continue;
		int flags = fcntl(fd, F_GETFL, 0);
		if (flags >= 0)
			fcntl(fd, F_SETFL, flags | O_NONBLOCK);
		int rc = connect(fd, ai->ai_addr, ai->ai_addrlen);
		if (rc == 0)
		{
			connected = 1;
		}
		else if (errno == EINPROGRESS)
		{
			struct pollfd pfd;
			pfd.fd = fd;
			pfd.events = POLLOUT;
			pfd.revents = 0;
			if (poll(&pfd, 1, timeout_ms) > 0 && (pfd.revents & POLLOUT))
			{
				int so_err = 0;
				socklen_t len = sizeof(so_err);
				if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &so_err, &len) == 0 && so_err == 0)
					connected = 1;
			}
		}
		close(fd);
	}
	freeaddrinfo(list);
	return connected;
}
