#import "ServerDoctor.h"
#import "Keychain.h"
#import "SSHClient.h"

@implementation ServerDoctor

// Runs a script as the SSH user. nil and *why on an SSH failure.
+ (NSString*)run:(NSString*)script server:(DalnyServer*)server log:(void (^)(NSString* line))log why:(NSString**)why
{
	if (!server.sshEnabled)
	{
		*why = @"SSH для этого сервера выключен, проверить xrdp нельзя.";
		return nil;
	}
	BOOL passwordAuth = [server.sshAuth isEqualToString:@"password"];
	NSError* secretError = nil;
	NSString* key = passwordAuth ? nil : [Keychain secretForAccount:server.sshKeyAccount error:&secretError];
	NSString* password = passwordAuth ? [Keychain secretForAccount:server.sshPasswordAccount error:&secretError] : nil;
	if (key.length == 0 && password.length == 0)
	{
		*why = secretError.localizedDescription ?: @"В Связке ключей нет пароля или ключа SSH для этого сервера.";
		return nil;
	}
	NSError* error = nil;
	NSString* output = [SSHClient runScript:script
	                                   host:server.effectiveSSHHost
	                                   port:(int)server.sshPort
	                               username:server.sshUsername.length ? server.sshUsername : server.username
	                                 keyPEM:key
	                               password:password
	                                askHost:^BOOL(NSString* fingerprint, BOOL changed) {
		                                (void)fingerprint;
		                                (void)changed;
		                                return NO;
	                                }
	                                    log:log
	                                  error:&error];
	if (!output)
		*why = error.localizedDescription ?: @"Команда SSH не выполнилась.";
	return output;
}

+ (NSString*)valueFor:(NSString*)name inOutput:(NSString*)output
{
	NSString* prefix = [name stringByAppendingString:@"="];
	for (NSString* line in [output componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]])
	{
		NSString* trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
		if ([trimmed hasPrefix:prefix])
			return [trimmed substringFromIndex:prefix.length];
	}
	return @"";
}

+ (NSString*)statusScriptForPort:(NSInteger)port
{
	return [NSString stringWithFormat:
	    @"P=%ld\n"
	    @"a=$(systemctl is-active xrdp 2>/dev/null); [ -n \"$a\" ] || a=unknown\n"
	    @"s=$(systemctl is-active xrdp-sesman 2>/dev/null); [ -n \"$s\" ] || s=unknown\n"
	    @"l=unknown\n"
	    @"if command -v ss >/dev/null 2>&1; then\n"
	    @"  if ss -ltn 2>/dev/null | awk 'NR>1{print $4}' | grep -Eq \"[:.]$P$\"; then l=yes; else l=no; fi\n"
	    @"fi\n"
	    @"echo \"DALNY_XRDP=$a\"\necho \"DALNY_SESMAN=$s\"\necho \"DALNY_LISTEN=$l\"\n",
	    (long)port];
}

+ (NSString*)diagnoseServer:(DalnyServer*)server log:(void (^)(NSString* line))log
{
	log(@"Туннель есть, а рабочий стол не открывается — проверяю xrdp на сервере по SSH…");
	NSString* why = nil;
	NSString* output = [self run:[self statusScriptForPort:server.port] server:server log:log why:&why];
	if (!output)
	{
		log([NSString stringWithFormat:@"Проверить xrdp не удалось: %@", why]);
		return nil;
	}
	NSString* xrdp = [self valueFor:@"DALNY_XRDP" inOutput:output];
	NSString* sesman = [self valueFor:@"DALNY_SESMAN" inOutput:output];
	NSString* listen = [self valueFor:@"DALNY_LISTEN" inOutput:output];
	log([NSString stringWithFormat:@"сервер: xrdp — %@, xrdp-sesman — %@, порт %ld слушается — %@.", xrdp, sesman,
	                               (long)server.port, listen]);
	BOOL xrdpDown = xrdp.length && ![xrdp isEqualToString:@"active"] && ![xrdp isEqualToString:@"unknown"];
	BOOL sesmanDown = sesman.length && ![sesman isEqualToString:@"active"] && ![sesman isEqualToString:@"unknown"];
	if (xrdpDown || sesmanDown)
		return [NSString stringWithFormat:@"Служба удалённого стола на сервере не работает (xrdp: %@, xrdp-sesman: %@). "
		                                  @"SSH при этом доступен. Нажмите «Починить xrdp и переподключиться».",
		                                  xrdp, sesman];
	if ([listen isEqualToString:@"no"])
		return [NSString stringWithFormat:@"xrdp на сервере запущен, но не принимает подключения на порту %ld: "
		                                  @"порт мог занять другой процесс (например, tailscaled) или xrdp завис. "
		                                  @"Нажмите «Починить xrdp и переподключиться».",
		                                  (long)server.port];
	log(@"xrdp на сервере работает — причина в другом.");
	return nil;
}

+ (NSString*)repairServer:(DalnyServer*)server log:(void (^)(NSString* line))log
{
	NSString* script = [[self statusScriptForPort:server.port]
	    stringByReplacingOccurrencesOfString:@"P="
	                              withString:@"out=$(sudo -n systemctl restart xrdp-sesman xrdp 2>&1) && r=ok || r=fail\n"
	                                         @"echo \"DALNY_REPAIR=$r\"\n"
	                                         @"printf '%s\\n' \"$out\" | head -n 3 | sed 's/^/DALNY_SUDO: /'\n"
	                                         @"sleep 2\nP="];
	NSString* why = nil;
	NSString* output = [self run:script server:server log:log why:&why];
	if (!output)
		return [NSString stringWithFormat:@"Не удалось выполнить команду по SSH: %@", why];
	for (NSString* line in [output componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]])
		if ([line hasPrefix:@"DALNY_SUDO: "] && line.length > 12)
			log([@"сервер: " stringByAppendingString:[line substringFromIndex:12]]);
	NSString* result = [self valueFor:@"DALNY_REPAIR" inOutput:output];
	if (![result isEqualToString:@"ok"])
	{
		BOOL needsPassword = [output rangeOfString:@"password" options:NSCaseInsensitiveSearch].location != NSNotFound;
		return needsPassword
		    ? [NSString stringWithFormat:@"На сервере нет права перезапускать xrdp без пароля. Если запускаете sudo на сервере вручную, "
		                                 @"нужен пароль sudo на сервере — обычно тот же пароль пользователя %@. "
		                                 @"Один раз выполните команды из README (раздел «Починка xrdp из Дальнего»): они разрешают только перезапуск xrdp и xrdp-sesman.",
		                                 server.sshUsername.length ? server.sshUsername : server.username]
		    : @"Перезапуск xrdp на сервере не удался. Подробности — в журнале.";
	}
	NSString* xrdp = [self valueFor:@"DALNY_XRDP" inOutput:output];
	NSString* sesman = [self valueFor:@"DALNY_SESMAN" inOutput:output];
	log([NSString stringWithFormat:@"xrdp перезапущен: xrdp — %@, xrdp-sesman — %@.", xrdp, sesman]);
	if (![xrdp isEqualToString:@"active"] && ![xrdp isEqualToString:@"unknown"])
		return [NSString stringWithFormat:@"xrdp перезапущен, но снова не работает (xrdp: %@). Посмотрите `journalctl -u xrdp` на сервере.", xrdp];
	return nil;
}

@end
