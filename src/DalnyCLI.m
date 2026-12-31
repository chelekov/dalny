#import "DalnyCLI.h"
#import "Keychain.h"
#import "NetworkAddress.h"
#import "SSHClient.h"
#import "Server.h"
#import "ServerDoctor.h"
#import "ServerStore.h"

#import <arpa/inet.h>
#import <netdb.h>
#import <stdio.h>

@implementation DalnyCLI

+ (BOOL)shouldHandleArguments:(int)argc argv:(const char* const*)argv
{
	if (argc < 2 || !argv || !argv[1])
		return NO;
	NSString* cmd = [NSString stringWithUTF8String:argv[1]];
	NSSet<NSString*>* commands = [NSSet setWithArray:@[
		@"version", @"list", @"add", @"key", @"check", @"open", @"remove",
		@"--help", @"-h", @"help", @"--version", @"-v"
	]];
	return [commands containsObject:cmd];
}

+ (void)printJSON:(id)object toStream:(FILE*)stream
{
	NSData* data = [NSJSONSerialization dataWithJSONObject:object
	                                               options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
	                                                 error:NULL];
	if (!data)
		return;
	fwrite(data.bytes, 1, data.length, stream);
	fputc('\n', stream);
}

+ (void)printError:(NSString*)message textMode:(BOOL)textMode
{
	if (textMode)
		fprintf(stderr, "Ошибка: %s\n", message.UTF8String);
	else
		[self printJSON:@{@"ok" : @NO, @"error" : message ?: @"Ошибка"} toStream:stderr];
}

+ (nullable DalnyServer*)findServer:(NSString*)query
{
	if (query.length == 0)
		return nil;
	NSArray<DalnyServer*>* servers = [ServerStore sharedStore].servers;
	for (DalnyServer* s in servers)
		if ([s.identifier caseInsensitiveCompare:query] == NSOrderedSame)
			return s;
	for (DalnyServer* s in servers)
		if ([s.name caseInsensitiveCompare:query] == NSOrderedSame)
			return s;
	for (DalnyServer* s in servers)
		if ([s.host caseInsensitiveCompare:query] == NSOrderedSame)
			return s;
	return nil;
}

+ (NSDictionary*)serverSummary:(DalnyServer*)s
{
	NSString* key = [Keychain secretForAccount:s.sshKeyAccount error:NULL];
	NSString* pwd = [Keychain secretForAccount:s.rdpPasswordAccount error:NULL];
	return @{
		@"id" : s.identifier ?: @"",
		@"name" : s.displayTitle ?: @"",
		@"host" : s.host ?: @"",
		@"user" : s.username ?: @"",
		@"rdpPort" : @(s.port),
		@"sshPort" : @(s.sshPort),
		@"connectMode" : s.connectMode ?: @"auto",
		@"connectMethod" : s.connectMethod ?: @"",
		@"hasKey" : @(key.length > 0),
		@"hasPassword" : @(pwd.length > 0)
	};
}

+ (nullable NSString*)resolveHost:(NSString*)host
{
	if (host.length == 0)
		return nil;
	struct addrinfo hints;
	memset(&hints, 0, sizeof(hints));
	hints.ai_socktype = SOCK_STREAM;
	hints.ai_family = AF_UNSPEC;
	struct addrinfo* res = NULL;
	if (getaddrinfo(host.UTF8String, NULL, &hints, &res) != 0 || !res)
		return nil;
	char buf[INET6_ADDRSTRLEN] = {0};
	void* addr = NULL;
	if (res->ai_family == AF_INET)
		addr = &((struct sockaddr_in*)res->ai_addr)->sin_addr;
	else if (res->ai_family == AF_INET6)
		addr = &((struct sockaddr_in6*)res->ai_addr)->sin6_addr;
	if (addr)
		inet_ntop(res->ai_family, addr, buf, sizeof(buf));
	freeaddrinfo(res);
	return buf[0] ? [NSString stringWithUTF8String:buf] : nil;
}

+ (int)printHelp:(BOOL)textMode
{
	NSString* usage =
	    @"Использование: dalny <команда> [аргументы] [--text]\n"
	    @"Команды:\n"
	    @"  version                                        Показать версию\n"
	    @"  list                                           Список карточек без секретов\n"
	    @"  add --name N --host H --user U                 Добавить карточку (без пароля)\n"
	    @"      [--ssh-port 22] [--rdp-port 3389] [--method auto|ssh|direct]\n"
	    @"  key <имя|id>                                   Создать/показать открытый ключ SSH\n"
	    @"  check <имя|id>                                 Диагностика без пароля\n"
	    @"  open <имя|id>                                  Открыть приложение на карточке\n"
	    @"  remove <имя|id> --yes                          Удалить карточку\n";
	if (textMode)
		fputs(usage.UTF8String, stdout);
	else
		[self printJSON:@{
			@"commands" : @[ @"version", @"list", @"add", @"key", @"check", @"open", @"remove" ],
			@"usage" : usage
		}
		       toStream:stdout];
	return 0;
}

+ (int)cmdVersion:(BOOL)textMode
{
	NSDictionary* info = [NSBundle mainBundle].infoDictionary;
	NSString* version = info[@"CFBundleShortVersionString"] ?: @"1.1.0";
	NSString* build = info[@"CFBundleVersion"] ?: @"1";
	if (textMode)
		printf("Дальний %s (сборка %s)\n", version.UTF8String, build.UTF8String);
	else
		[self printJSON:@{@"version" : version, @"build" : build} toStream:stdout];
	return 0;
}

+ (int)cmdList:(BOOL)textMode
{
	NSArray<DalnyServer*>* servers = [ServerStore sharedStore].servers;
	NSMutableArray<NSDictionary*>* out = [NSMutableArray arrayWithCapacity:servers.count];
	for (DalnyServer* s in servers)
		[out addObject:[self serverSummary:s]];
	if (textMode)
	{
		if (out.count == 0)
		{
			puts("Список серверов пуст.");
			return 0;
		}
		for (NSDictionary* d in out)
		{
			printf("%s  %s@%s  RDP:%ld SSH:%ld  способ:%s%s  ключ:%s  пароль:%s  [%s]\n",
			       [d[@"name"] UTF8String], [d[@"user"] UTF8String], [d[@"host"] UTF8String],
			       [d[@"rdpPort"] longValue], [d[@"sshPort"] longValue], [d[@"connectMode"] UTF8String],
			       [d[@"connectMethod"] length] ? [[NSString stringWithFormat:@"(%@)", d[@"connectMethod"]] UTF8String] : "",
			       [d[@"hasKey"] boolValue] ? "да" : "нет", [d[@"hasPassword"] boolValue] ? "да" : "нет",
			       [d[@"id"] UTF8String]);
		}
	}
	else
	{
		[self printJSON:@{@"servers" : out} toStream:stdout];
	}
	return 0;
}

+ (int)cmdAdd:(NSArray<NSString*>*)args textMode:(BOOL)textMode
{
	NSString* name = @"";
	NSString* host = @"";
	NSString* user = @"";
	NSInteger sshPort = 22;
	NSInteger rdpPort = 3389;
	NSString* method = @"auto";

	for (NSUInteger i = 0; i < args.count; i++)
	{
		NSString* arg = args[i];
		if ([arg isEqualToString:@"--text"])
			continue;
		if ([arg isEqualToString:@"--password"] || [arg isEqualToString:@"-p"] ||
		    [arg hasPrefix:@"--password="] || [arg isEqualToString:@"--ssh-password"] ||
		    [arg hasPrefix:@"--ssh-password="])
		{
			[self printError:@"Пароль нельзя передавать через командную строку. Введите его в окне «Дальнего»."
			        textMode:textMode];
			return 2;
		}
		NSString* val = (i + 1 < args.count) ? args[i + 1] : nil;
		if ([arg isEqualToString:@"--name"] && val)
		{
			name = val;
			i++;
		}
		else if ([arg isEqualToString:@"--host"] && val)
		{
			host = val;
			i++;
		}
		else if ([arg isEqualToString:@"--user"] && val)
		{
			user = val;
			i++;
		}
		else if ([arg isEqualToString:@"--ssh-port"] && val)
		{
			sshPort = val.integerValue;
			i++;
		}
		else if ([arg isEqualToString:@"--rdp-port"] && val)
		{
			rdpPort = val.integerValue;
			i++;
		}
		else if ([arg isEqualToString:@"--method"] && val)
		{
			method = val.lowercaseString;
			i++;
		}
		else
		{
			[self printError:[NSString stringWithFormat:@"Неизвестный или неполный аргумент: %@", arg] textMode:textMode];
			return 2;
		}
	}

	if (![method isEqualToString:@"auto"] && ![method isEqualToString:@"ssh"] && ![method isEqualToString:@"direct"])
	{
		[self printError:@"Недопустимый --method. Допустимо: auto, ssh, direct." textMode:textMode];
		return 2;
	}

	DalnyServer* server = [DalnyServer newServer];
	server.name = name.length ? name : host;
	server.host = host;
	server.username = user;
	server.port = rdpPort;
	server.sshPort = sshPort;
	server.connectMode = method;
	server.sshEnabled = ![method isEqualToString:@"direct"];

	NSString* problem = [server validationProblem];
	if (problem)
	{
		[self printError:problem textMode:textMode];
		return 2;
	}

	[[ServerStore sharedStore] addServer:server];
	NSDictionary* summary = [self serverSummary:server];
	if (textMode)
		printf("Карточка «%s» добавлена (%s@%s, id %s). Пароль введите в окне «Дальнего».\n",
		       server.displayTitle.UTF8String, server.username.UTF8String, server.host.UTF8String,
		       server.identifier.UTF8String);
	else
		[self printJSON:@{@"ok" : @YES, @"server" : summary} toStream:stdout];
	return 0;
}

+ (int)cmdKey:(NSArray<NSString*>*)args textMode:(BOOL)textMode
{
	NSString* target = nil;
	for (NSString* a in args)
		if (![a isEqualToString:@"--text"])
		{
			target = a;
			break;
		}
	DalnyServer* server = [self findServer:target];
	if (!server)
	{
		[self printError:@"Сервер не найден." textMode:textMode];
		return 1;
	}
	BOOL created = NO;
	NSString* priv = [Keychain secretForAccount:server.sshKeyAccount error:NULL];
	if (server.sshPublicKey.length == 0 || priv.length == 0)
	{
		NSError* error = nil;
		NSString* pub = nil;
		NSString* newPriv = nil;
		if (![SSHClient generateEd25519PublicKey:&pub privateKey:&newPriv error:&error])
		{
			[self printError:error.localizedDescription ?: @"Не удалось создать ключ." textMode:textMode];
			return 1;
		}
		if (![Keychain setSecret:newPriv account:server.sshKeyAccount error:&error])
		{
			[self printError:error.localizedDescription ?: @"Не удалось сохранить ключ в Связке ключей."
			        textMode:textMode];
			return 1;
		}
		server.sshPublicKey = pub ?: @"";
		[[ServerStore sharedStore] save];
		created = YES;
	}
	NSString* cmd = [SSHClient authorizedKeysCommandForPublicKey:server.sshPublicKey];
	if (textMode)
	{
		printf("%s\nОткрытый ключ:\n%s\n\nКоманда для сервера:\n%s\n",
		       created ? "Создан новый ключ ed25519." : "Ключ уже создан.",
		       server.sshPublicKey.UTF8String, cmd.UTF8String);
	}
	else
	{
		[self printJSON:@{
			@"ok" : @YES,
			@"id" : server.identifier ?: @"",
			@"name" : server.displayTitle ?: @"",
			@"created" : @(created),
			@"publicKey" : server.sshPublicKey ?: @"",
			@"authorizedKeysCommand" : cmd ?: @""
		}
		       toStream:stdout];
	}
	return 0;
}

+ (int)cmdCheck:(NSArray<NSString*>*)args textMode:(BOOL)textMode
{
	NSString* target = nil;
	for (NSString* a in args)
		if (![a isEqualToString:@"--text"])
		{
			target = a;
			break;
		}
	DalnyServer* server = [self findServer:target];
	if (!server)
	{
		[self printError:@"Сервер не найден." textMode:textMode];
		return 1;
	}
	NSString* resolved = [self resolveHost:server.host];
	BOOL dnsOk = resolved.length > 0;
	BOOL tcp22 = dalny_probe_tcp(server.effectiveSSHHost.UTF8String, (int)server.sshPort, 3000) != 0;
	BOOL tcp3389 = dalny_probe_tcp(server.host.UTF8String, (int)server.port, 3000) != 0;
	BOOL tailscale = [DalnyServer isTailscaleHost:server.host];
	BOOL lan = dalny_is_lan_host(server.host.UTF8String) != 0;
	BOOL hostKeyKnown = [SSHClient knownHostsContainsHost:server.effectiveSSHHost port:(int)server.sshPort];

	NSString* keyPEM = [Keychain secretForAccount:server.sshKeyAccount error:NULL];
	BOOL hasKey = keyPEM.length > 0;
	BOOL keyAuthOk = NO;
	NSString* keyAuthDetail = @"нет ключа";
	NSString* xrdpStatus = @"не проверялся";

	if (hasKey && !hostKeyKnown)
	{
		keyAuthDetail = @"ключ хоста ещё не подтверждён (подключитесь один раз в приложении)";
	}
	else if (hasKey && tcp22)
	{
		NSError* err = nil;
		NSString* sshUser = server.sshUsername.length ? server.sshUsername : server.username;
		keyAuthOk = [SSHClient testKeyAuthHost:server.effectiveSSHHost
		                                  port:(int)server.sshPort
		                              username:sshUser
		                                keyPEM:keyPEM
		                                 error:&err];
		keyAuthDetail = keyAuthOk ? @"ok" : (err.localizedDescription ?: @"ключ не принят");
	}
	else if (hasKey && !tcp22)
	{
		keyAuthDetail = @"порт SSH недоступен";
	}

	if (keyAuthOk)
	{
		/* Reuse ServerDoctor without touching any passwords: pass a copy configured for key auth. */
		DalnyServer* probe = [DalnyServer serverFromDictionary:[server dictionaryRepresentation] newIdentity:NO];
		probe.sshEnabled = YES;
		probe.sshAuth = @"key";
		NSMutableArray<NSString*>* lines = [NSMutableArray array];
		NSString* problem = [ServerDoctor diagnoseServer:probe
		                                             log:^(NSString* line) {
			                                             if (line.length)
				                                             [lines addObject:line];
		                                             }];
		xrdpStatus = problem ?: @"active";
	}

	NSDictionary* result = @{
		@"ok" : @YES,
		@"id" : server.identifier ?: @"",
		@"name" : server.displayTitle ?: @"",
		@"host" : server.host ?: @"",
		@"dns" : @{@"ok" : @(dnsOk), @"address" : resolved ?: @""},
		@"tcpSSH" : @{@"port" : @(server.sshPort), @"open" : @(tcp22)},
		@"tcpRDP" : @{@"port" : @(server.port), @"open" : @(tcp3389)},
		@"tailscale" : @(tailscale),
		@"lan" : @(lan),
		@"hostKeyKnown" : @(hostKeyKnown),
		@"hasKey" : @(hasKey),
		@"keyAuth" : @{@"ok" : @(keyAuthOk), @"detail" : keyAuthDetail},
		@"xrdp" : xrdpStatus
	};

	if (textMode)
	{
		printf("Проверка «%s» (%s):\n", server.displayTitle.UTF8String, server.host.UTF8String);
		printf("  DNS: %s%s\n", dnsOk ? "да" : "нет",
		       dnsOk ? [[NSString stringWithFormat:@" (%@)", resolved] UTF8String] : "");
		printf("  TCP SSH (%ld): %s\n", (long)server.sshPort, tcp22 ? "открыт" : "недоступен");
		printf("  TCP RDP (%ld): %s\n", (long)server.port, tcp3389 ? "открыт" : "недоступен");
		printf("  Tailscale: %s, локальная сеть: %s\n", tailscale ? "да" : "нет", lan ? "да" : "нет");
		printf("  Ключ хоста известен: %s\n", hostKeyKnown ? "да" : "нет");
		printf("  Вход по ключу «Дальнего»: %s (%s)\n", keyAuthOk ? "да" : "нет", keyAuthDetail.UTF8String);
		printf("  xrdp: %s\n", xrdpStatus.UTF8String);
	}
	else
	{
		[self printJSON:result toStream:stdout];
	}
	return 0;
}

+ (int)cmdOpen:(NSArray<NSString*>*)args textMode:(BOOL)textMode
{
	NSString* target = nil;
	for (NSString* a in args)
		if (![a isEqualToString:@"--text"])
		{
			target = a;
			break;
		}
	DalnyServer* server = [self findServer:target];
	if (!server)
	{
		[self printError:@"Сервер не найден." textMode:textMode];
		return 1;
	}
	NSString* bundlePath = [NSBundle mainBundle].bundlePath;
	NSTask* task = [NSTask new];
	task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/open"];
	task.arguments = @[ @"-a", bundlePath, @"--args", @"--open-server", server.identifier ];
	NSError* err = nil;
	if (![task launchAndReturnError:&err])
	{
		[self printError:err.localizedDescription ?: @"Не удалось открыть приложение." textMode:textMode];
		return 1;
	}
	[task waitUntilExit];
	if (task.terminationStatus != 0)
	{
		[self printError:@"Команда open завершилась с ошибкой." textMode:textMode];
		return 1;
	}
	if (textMode)
		printf("Открываю «%s» в приложении «Дальний».\n", server.displayTitle.UTF8String);
	else
		[self printJSON:@{@"ok" : @YES, @"opened" : server.identifier ?: @"", @"name" : server.displayTitle ?: @""}
		       toStream:stdout];
	return 0;
}

+ (int)cmdRemove:(NSArray<NSString*>*)args textMode:(BOOL)textMode
{
	NSString* target = nil;
	BOOL confirmed = NO;
	for (NSString* a in args)
	{
		if ([a isEqualToString:@"--text"])
			continue;
		if ([a isEqualToString:@"--yes"])
			confirmed = YES;
		else if (!target)
			target = a;
	}
	if (!confirmed)
	{
		[self printError:@"Для удаления требуется флаг --yes." textMode:textMode];
		return 2;
	}
	DalnyServer* server = [self findServer:target];
	if (!server)
	{
		[self printError:@"Сервер не найден." textMode:textMode];
		return 1;
	}
	NSString* removedId = server.identifier ?: @"";
	NSString* removedName = server.displayTitle ?: @"";
	[Keychain deleteAccount:server.rdpPasswordAccount error:NULL];
	[Keychain deleteAccount:server.sshPasswordAccount error:NULL];
	[Keychain deleteAccount:server.sshKeyAccount error:NULL];
	[[ServerStore sharedStore] removeServer:server];
	if (textMode)
		printf("Сервер «%s» удалён.\n", removedName.UTF8String);
	else
		[self printJSON:@{@"ok" : @YES, @"removed" : removedId, @"name" : removedName} toStream:stdout];
	return 0;
}

+ (int)runWithArguments:(int)argc argv:(const char* const*)argv
{
	NSMutableArray<NSString*>* all = [NSMutableArray array];
	BOOL textMode = NO;
	for (int i = 1; i < argc; i++)
	{
		NSString* s = [NSString stringWithUTF8String:argv[i]];
		if ([s isEqualToString:@"--text"])
			textMode = YES;
		[all addObject:s];
	}
	if (all.count == 0)
		return [self printHelp:textMode];
	NSString* cmd = all[0];
	NSArray<NSString*>* rest = [all subarrayWithRange:NSMakeRange(1, all.count - 1)];

	if ([cmd isEqualToString:@"--help"] || [cmd isEqualToString:@"-h"] || [cmd isEqualToString:@"help"])
		return [self printHelp:textMode];
	if ([cmd isEqualToString:@"version"] || [cmd isEqualToString:@"--version"] || [cmd isEqualToString:@"-v"])
		return [self cmdVersion:textMode];
	if ([cmd isEqualToString:@"list"])
		return [self cmdList:textMode];
	if ([cmd isEqualToString:@"add"])
		return [self cmdAdd:rest textMode:textMode];
	if ([cmd isEqualToString:@"key"])
		return [self cmdKey:rest textMode:textMode];
	if ([cmd isEqualToString:@"check"])
		return [self cmdCheck:rest textMode:textMode];
	if ([cmd isEqualToString:@"open"])
		return [self cmdOpen:rest textMode:textMode];
	if ([cmd isEqualToString:@"remove"])
		return [self cmdRemove:rest textMode:textMode];

	[self printError:[NSString stringWithFormat:@"Неизвестная команда: %@", cmd] textMode:textMode];
	return 2;
}

@end
