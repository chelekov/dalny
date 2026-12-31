#ifndef DALNY_NETWORK_ADDRESS_H
#define DALNY_NETWORK_ADDRESS_H

#ifdef __cplusplus
extern "C"
{
#endif

int dalny_is_tailscale_host(const char* host);
int dalny_is_lan_host(const char* host);
/* Returns 1 only for Tailscale or private/LAN addresses. Never returns 1 for public hosts. */
int dalny_allows_auto_direct(const char* host);
/* Short non-blocking TCP connect probe. Returns 1 if connected within timeout_ms, 0 otherwise. */
int dalny_probe_tcp(const char* host, int port, int timeout_ms);

#ifdef __cplusplus
}
#endif

#endif
