#ifndef DALNY_SESSION_H
#define DALNY_SESSION_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

typedef struct RDPSession RDPSession;

typedef struct RDPParams
{
	char host[256];
	int port;
	char username[128];
	char password[256];
	int width;
	int height;
	int colorDepth; /* 8, 16 or 32 */
	int profile; /* 0 economy, 1 balanced, 2 quality, 3 extreme economy */
	int clipboard;
	char trustedFingerprint[512];
	char pluginsDir[1024];
} RDPParams;

/* disconnected(fatal): 0 retry, 1 stop, RDP_FATAL_CREDENTIALS stop and ask for login/password. */
#define RDP_FATAL_CREDENTIALS 2

typedef struct RDPHandlers
{
	void* ctx;
	void (*logmsg)(void* ctx, const char* line);
	void (*frame)(void* ctx, const uint8_t* bgra, int width, int height, int stride, int x, int y,
	              int w, int h);
	void (*resized)(void* ctx, int width, int height);
	void (*clipboard_text)(void* ctx, const char* utf8);
	/* Server copied a picture. dib is CF_DIB or CF_DIBV5 data (header plus pixels, no file header). */
	void (*clipboard_image)(void* ctx, const uint8_t* dib, size_t length, int isV5);
	int (*ask_certificate)(void* ctx, const char* fingerprint, int changed);
	void (*certificate_migrated)(void* ctx, const char* fullFingerprint);
	void (*disconnected)(void* ctx, int fatal, const char* reason);
	/* Link quality, from the session thread. rttMs >= 0: a probe was answered after rttMs.
	   rttMs < 0: no answer for stalledMs so far. proven: the server has answered probes in this
	   session, so silence means the link, not an unsupported probe. */
	void (*link)(void* ctx, int rttMs, int stalledMs, int proven);
} RDPHandlers;

RDPSession* rdp_session_create(const RDPParams* params, const RDPHandlers* handlers);
void rdp_session_start(RDPSession* session);
void rdp_session_stop(RDPSession* session);
void rdp_session_destroy(RDPSession* session);

void rdp_session_send_scancode(RDPSession* session, uint32_t rdpScancode, int down, int repeat);
/* button: 0 move, 1 left, 2 right, 3 middle. down is ignored for move.
   wheelNotches is separate so a click and a wheel are not mixed. */
void rdp_session_send_mouse(RDPSession* session, int x, int y, int button, int down);
void rdp_session_send_wheel(RDPSession* session, int wheelNotches);
void rdp_session_request_resize(RDPSession* session, int width, int height);
void rdp_session_set_clipboard_utf8(RDPSession* session, const char* utf8);
/* Mac clipboard for the server. utf8 and dib may be NULL. dib is CF_DIB data
   (BITMAPINFOHEADER plus pixels). Both may be offered at once. */
void rdp_session_set_clipboard(RDPSession* session, const char* utf8, const uint8_t* dib,
                               size_t dibLength);
/* Alt(left)+Shift(left) press and release: the XKB grp:alt_shift_toggle language switch. */
void rdp_session_send_language_toggle(RDPSession* session);
void rdp_session_remote_size(RDPSession* session, int* width, int* height);

#ifdef __cplusplus
}
#endif

#endif
