#include "../src/NetworkAddress.h"

#include <assert.h>
#include <stdio.h>

int main(void)
{
	/* Tailscale IPv4 100.64.0.0/10 and *.ts.net */
	assert(dalny_is_tailscale_host("100.64.0.1") == 1);
	assert(dalny_is_tailscale_host("100.100.100.100") == 1);
	assert(dalny_is_tailscale_host("100.127.255.254") == 1);
	assert(dalny_is_tailscale_host("my-box.tail1234.ts.net") == 1);
	assert(dalny_is_tailscale_host("MY-BOX.TS.NET.") == 1);
	assert(dalny_is_tailscale_host("fd7a:115c:a1e0::1") == 1);
	assert(dalny_is_tailscale_host("100.63.255.255") == 0);
	assert(dalny_is_tailscale_host("100.128.0.1") == 0);

	/* LAN */
	assert(dalny_is_lan_host("10.0.0.5") == 1);
	assert(dalny_is_lan_host("172.16.0.1") == 1);
	assert(dalny_is_lan_host("172.31.255.254") == 1);
	assert(dalny_is_lan_host("192.168.1.42") == 1);
	assert(dalny_is_lan_host("127.0.0.1") == 1);
	assert(dalny_is_lan_host("workstation.local") == 1);
	assert(dalny_is_lan_host("172.15.255.255") == 0);
	assert(dalny_is_lan_host("172.32.0.1") == 0);

	/* Public addresses must NEVER allow auto-direct */
	assert(dalny_allows_auto_direct("8.8.8.8") == 0);
	assert(dalny_allows_auto_direct("1.1.1.1") == 0);
	assert(dalny_allows_auto_direct("198.51.100.10") == 0);
	assert(dalny_allows_auto_direct("example.com") == 0);
	assert(dalny_allows_auto_direct("ts.net") == 0);
	assert(dalny_allows_auto_direct("") == 0);

	/* Tailscale and LAN allow auto-direct */
	assert(dalny_allows_auto_direct("100.64.10.20") == 1);
	assert(dalny_allows_auto_direct("dev.tail0000.ts.net") == 1);
	assert(dalny_allows_auto_direct("192.168.0.10") == 1);

	puts("test_network ok");
	return 0;
}
