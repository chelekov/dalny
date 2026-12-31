#import "AppDelegate.h"
#import "DalnyLog.h"
#import "Keychain.h"
#import "LanguageSetup.h"
#import "Updater.h"
#import "ServerEditor.h"
#import "ServerStore.h"
#import "SessionWindow.h"
#import "SSHClient.h"

@implementation AppDelegate
{
	NSWindow* _window;
	NSTableView* _table;
	NSBox* _emptyCard;
	NSMutableArray<SessionWindow*>* _sessions;
	ServerEditor* _editor;
	NSWindow* _settingsWindow;
	NSSecureTextField* _tokenField;
}

- (void)applicationDidFinishLaunching:(NSNotification*)notification
{
	_sessions = [NSMutableArray array];
	[SSHClient removeLeftoverFiles];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                         selector:@selector(sessionFinished:)
	                                             name:@"DalnySessionFinished"
	                                           object:nil];
	[self buildMenu];
	[self buildWindow];
	[self reload];
	/* The window is up: this copy works, the update script may delete the previous one. */
	[Updater confirmLaunch];
	[self openRequestedServerFromArguments];
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		[Updater checkSilently];
	});
}

- (void)buildMenu
{
	NSMenu* main = [NSMenu new];
	NSMenuItem* appItem = [NSMenuItem new];
	NSMenu* appMenu = [[NSMenu alloc] initWithTitle:@"Дальний"];
	[appMenu addItemWithTitle:@"О программе «Дальний»" action:@selector(showAbout:) keyEquivalent:@""];
	[appMenu addItemWithTitle:@"Настройки…" action:@selector(showSettings:) keyEquivalent:@","];
	[appMenu addItemWithTitle:@"Проверить обновления" action:@selector(checkForUpdates:) keyEquivalent:@""];
	[appMenu addItem:[NSMenuItem separatorItem]];
	[appMenu addItemWithTitle:@"Скрыть Дальний" action:@selector(hide:) keyEquivalent:@"h"];
	[appMenu addItemWithTitle:@"Выйти" action:@selector(terminate:) keyEquivalent:@"q"];
	appItem.submenu = appMenu;
	[main addItem:appItem];

	NSMenuItem* fileItem = [NSMenuItem new];
	NSMenu* fileMenu = [[NSMenu alloc] initWithTitle:@"Файл"];
	[fileMenu addItemWithTitle:@"Новый сервер" action:@selector(addServer:) keyEquivalent:@"n"];
	[fileMenu addItemWithTitle:@"Дублировать сервер" action:@selector(duplicateServer:) keyEquivalent:@"d"];
	[fileMenu addItemWithTitle:@"Импорт сервера…" action:@selector(importServer:) keyEquivalent:@""];
	[fileMenu addItemWithTitle:@"Экспорт сервера…" action:@selector(exportServer:) keyEquivalent:@""];
	[fileMenu addItem:[NSMenuItem separatorItem]];
	[fileMenu addItemWithTitle:@"Подключиться" action:@selector(connect:) keyEquivalent:@"\r"];
	fileItem.submenu = fileMenu;
	[main addItem:fileItem];

	/* Session commands go down the responder chain to the key session window. The setup item
	 * also works from the server list for the selected server. */
	NSMenuItem* sessionItem = [NSMenuItem new];
	NSMenu* sessionMenu = [[NSMenu alloc] initWithTitle:@"Подключение"];
	NSMenuItem* toggle = [sessionMenu addItemWithTitle:@"Переключить язык (RU/EN)"
	                                            action:@selector(switchLanguage:)
	                                     keyEquivalent:@" "];
	toggle.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
	toggle.toolTip = @"Отправляет на сервер ⌥ Option + ⇧ Shift. Можно и просто нажать ⌥ Option + ⇧ Shift.";
	[sessionMenu addItemWithTitle:@"Настроить сервер (язык, буфер обмена)…"
	                       action:@selector(configureServerLanguage:)
	                keyEquivalent:@""];
	[sessionMenu addItem:[NSMenuItem separatorItem]];
	[sessionMenu addItemWithTitle:@"Переподключиться" action:@selector(reconnectNow:) keyEquivalent:@""];
	NSMenuItem* extreme = [sessionMenu addItemWithTitle:@"Экстремальная экономия (640x480, 256 цветов)"
	                                             action:@selector(toggleExtremeEconomy:)
	                                      keyEquivalent:@""];
	extreme.toolTip = @"Для очень плохой связи. Переподключает сеанс; сервер откроет отдельный сеанс в 8 битах.";
	sessionItem.submenu = sessionMenu;
	[main addItem:sessionItem];

	NSMenuItem* editItem = [NSMenuItem new];
	NSMenu* editMenu = [[NSMenu alloc] initWithTitle:@"Правка"];
	[editMenu addItemWithTitle:@"Копировать" action:@selector(copy:) keyEquivalent:@"c"];
	[editMenu addItemWithTitle:@"Вставить" action:@selector(paste:) keyEquivalent:@"v"];
	[editMenu addItemWithTitle:@"Выбрать всё" action:@selector(selectAll:) keyEquivalent:@"a"];
	editItem.submenu = editMenu;
	[main addItem:editItem];

	NSMenuItem* windowItem = [NSMenuItem new];
	NSMenu* windowMenu = [[NSMenu alloc] initWithTitle:@"Окно"];
	[windowMenu addItemWithTitle:@"Журнал" action:@selector(showJournal:) keyEquivalent:@"l"];
	[windowMenu addItemWithTitle:@"Скопировать журнал" action:@selector(copyJournal:) keyEquivalent:@""];
	[windowMenu addItemWithTitle:@"Минимизировать" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
	[windowMenu addItemWithTitle:@"Масштаб" action:@selector(performZoom:) keyEquivalent:@""];
	windowItem.submenu = windowMenu;
	[main addItem:windowItem];
	[NSApp setMainMenu:main];
	[NSApp setWindowsMenu:windowMenu];
}

- (void)buildWindow
{
	_window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 760, 480)
	                                     styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
	                                               NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
	                                       backing:NSBackingStoreBuffered
	                                         defer:NO];
	_window.title = @"Дальний";
	_window.minSize = NSMakeSize(560, 320);
	[_window center];

	_table = [NSTableView new];
	_table.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
	_table.doubleAction = @selector(connect:);
	_table.target = self;
	NSArray* titles = @[ @"Название", @"Адрес", @"Пользователь", @"Туннель" ];
	NSArray* ids = @[ @"name", @"host", @"user", @"ssh" ];
	for (NSUInteger i = 0; i < titles.count; i++)
	{
		NSTableColumn* column = [[NSTableColumn alloc] initWithIdentifier:ids[i]];
		column.title = titles[i];
		column.width = i == 0 ? 180 : 150;
		[_table addTableColumn:column];
	}
	_table.dataSource = (id<NSTableViewDataSource>)self;
	_table.delegate = (id<NSTableViewDelegate>)self;
	NSScrollView* scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
	scroll.documentView = _table;
	scroll.hasVerticalScroller = YES;
	scroll.translatesAutoresizingMaskIntoConstraints = NO;

	_emptyCard = [NSBox new];
	_emptyCard.boxType = NSBoxCustom;
	_emptyCard.cornerRadius = 10;
	_emptyCard.borderWidth = 1;
	_emptyCard.borderColor = NSColor.separatorColor;
	_emptyCard.fillColor = NSColor.controlBackgroundColor;
	_emptyCard.contentViewMargins = NSMakeSize(20, 18);
	_emptyCard.translatesAutoresizingMaskIntoConstraints = NO;
	NSTextField* emptyText = [NSTextField
	    wrappingLabelWithString:@"Добавьте сервер: адрес, пользователь и пароль. Остальное «Дальний» настроит сам."];
	emptyText.alignment = NSTextAlignmentCenter;
	emptyText.preferredMaxLayoutWidth = 380;
	NSButton* emptyAdd = [NSButton buttonWithTitle:@"Добавить сервер" target:self action:@selector(addServer:)];
	emptyAdd.bezelStyle = NSBezelStyleRounded;
	NSStackView* emptyStack = [NSStackView stackViewWithViews:@[ emptyText, emptyAdd ]];
	emptyStack.orientation = NSUserInterfaceLayoutOrientationVertical;
	emptyStack.alignment = NSLayoutAttributeCenterX;
	emptyStack.spacing = 12;
	emptyStack.translatesAutoresizingMaskIntoConstraints = NO;
	[_emptyCard.contentView addSubview:emptyStack];
	[NSLayoutConstraint activateConstraints:@[
		[emptyStack.leadingAnchor constraintEqualToAnchor:_emptyCard.contentView.leadingAnchor],
		[emptyStack.trailingAnchor constraintEqualToAnchor:_emptyCard.contentView.trailingAnchor],
		[emptyStack.topAnchor constraintEqualToAnchor:_emptyCard.contentView.topAnchor],
		[emptyStack.bottomAnchor constraintEqualToAnchor:_emptyCard.contentView.bottomAnchor]
	]];

	NSString* bundlePath = [NSBundle mainBundle].bundlePath ?: @"";
	NSString* userApps = [NSHomeDirectory() stringByAppendingPathComponent:@"Applications/"];
	BOOL outsideApps = ![bundlePath hasPrefix:@"/Applications/"] && ![bundlePath hasPrefix:userApps];
	NSTextField* moveHint = nil;
	if (outsideApps)
	{
		moveHint = [NSTextField wrappingLabelWithString:@"Перетащите «Дальний» в Программы, чтобы работали обновления."];
		moveHint.textColor = NSColor.systemOrangeColor;
		moveHint.translatesAutoresizingMaskIntoConstraints = NO;
	}

	NSButton* add = [NSButton buttonWithTitle:@"Добавить" target:self action:@selector(addServer:)];
	NSButton* edit = [NSButton buttonWithTitle:@"Изменить" target:self action:@selector(editServer:)];
	NSButton* remove = [NSButton buttonWithTitle:@"Удалить" target:self action:@selector(deleteServer:)];
	NSButton* connect = [NSButton buttonWithTitle:@"Подключиться" target:self action:@selector(connect:)];
	NSButton* import = [NSButton buttonWithTitle:@"Импорт" target:self action:@selector(importServer:)];
	NSButton* export = [NSButton buttonWithTitle:@"Экспорт" target:self action:@selector(exportServer:)];
	NSStackView* buttons = [NSStackView stackViewWithViews:@[ add, edit, remove, connect, import, export ]];
	buttons.orientation = NSUserInterfaceLayoutOrientationHorizontal;
	buttons.spacing = 8;
	buttons.translatesAutoresizingMaskIntoConstraints = NO;

	NSView* content = _window.contentView;
	if (moveHint)
		[content addSubview:moveHint];
	[content addSubview:scroll];
	[content addSubview:_emptyCard];
	[content addSubview:buttons];
	NSMutableArray<NSLayoutConstraint*>* constraints = [NSMutableArray arrayWithArray:@[
		[buttons.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:12],
		[buttons.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-12],
		[scroll.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:12],
		[scroll.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-12],
		[scroll.bottomAnchor constraintEqualToAnchor:buttons.topAnchor constant:-12],
		[_emptyCard.centerXAnchor constraintEqualToAnchor:scroll.centerXAnchor],
		[_emptyCard.centerYAnchor constraintEqualToAnchor:scroll.centerYAnchor],
		[_emptyCard.widthAnchor constraintLessThanOrEqualToAnchor:scroll.widthAnchor constant:-40]
	]];
	if (moveHint)
	{
		[constraints addObjectsFromArray:@[
			[moveHint.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:12],
			[moveHint.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-12],
			[moveHint.topAnchor constraintEqualToAnchor:content.topAnchor constant:10],
			[scroll.topAnchor constraintEqualToAnchor:moveHint.bottomAnchor constant:8]
		]];
	}
	else
	{
		[constraints addObject:[scroll.topAnchor constraintEqualToAnchor:content.topAnchor constant:12]];
	}
	[NSLayoutConstraint activateConstraints:constraints];
	[_window makeKeyAndOrderFront:nil];
}

- (void)reload
{
	[_table reloadData];
	_emptyCard.hidden = [ServerStore sharedStore].servers.count > 0;
}

- (DalnyServer*)selectedServer
{
	NSInteger row = _table.selectedRow;
	if (row < 0 || row >= (NSInteger)[ServerStore sharedStore].servers.count)
		return nil;
	return [ServerStore sharedStore].servers[(NSUInteger)row];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView*)tableView
{
	(void)tableView;
	return (NSInteger)[ServerStore sharedStore].servers.count;
}

- (id)tableView:(NSTableView*)tableView objectValueForTableColumn:(NSTableColumn*)column row:(NSInteger)row
{
	(void)tableView;
	DalnyServer* server = [ServerStore sharedStore].servers[(NSUInteger)row];
	if ([column.identifier isEqualToString:@"name"])
		return server.displayTitle;
	if ([column.identifier isEqualToString:@"host"])
		return [NSString stringWithFormat:@"%@:%ld", server.host, (long)server.port];
	if ([column.identifier isEqualToString:@"user"])
		return server.username;
	if ([server.connectMode isEqualToString:@"direct"])
		return @"напрямую";
	if ([server.connectMode isEqualToString:@"ssh"])
		return @"SSH";
	return @"авто";
}

- (void)openEditor:(DalnyServer*)server
{
	_editor = [[ServerEditor alloc] initWithServer:server];
	__weak typeof(self) weakSelf = self;
	BOOL exists = [[ServerStore sharedStore] serverWithIdentifier:server.identifier] != nil;
	_editor.onSave = ^(DalnyServer* saved) {
		if (!exists)
			[[ServerStore sharedStore] addServer:saved];
		else
			[[ServerStore sharedStore] save];
		[weakSelf reload];
	};
	[_editor showWindow:nil];
	[_editor.window center];
}

- (void)addServer:(id)sender
{
	[self openEditor:[DalnyServer newServer]];
}


- (void)duplicateServer:(id)sender
{
	(void)sender;
	DalnyServer* source = [self selectedServer];
	if (!source)
		return;
	DalnyServer* copy = [DalnyServer serverFromDictionary:[source dictionaryRepresentation] newIdentity:YES];
	if (!copy)
		return;
	/* Duplicate never carries password, private/public SSH key, certificate fingerprint, or connectMethod. */
	copy.certFingerprint = @"";
	copy.sshPublicKey = @"";
	copy.connectMethod = @"";
	copy.name = [source.displayTitle stringByAppendingString:@" (копия)"];
	[[ServerStore sharedStore] addServer:copy];
	[self reload];
	[self openEditor:copy];
}

- (void)editServer:(id)sender
{
	DalnyServer* server = [self selectedServer];
	if (!server)
		return;
	[self openEditor:server];
}

- (void)deleteServer:(id)sender
{
	DalnyServer* server = [self selectedServer];
	if (!server)
		return;
	NSAlert* alert = [NSAlert new];
	alert.messageText = @"Удалить сервер?";
	alert.informativeText = @"Пароль и ключ тоже будут стёрты из Связки ключей на этом Маке.";
	[alert addButtonWithTitle:@"Удалить"];
	[alert addButtonWithTitle:@"Отмена"];
	if ([alert runModal] != NSAlertFirstButtonReturn)
		return;
	NSError* keychainError = nil;
	for (NSString* account in @[ server.rdpPasswordAccount, server.sshPasswordAccount, server.sshKeyAccount ])
	{
		if (![Keychain deleteAccount:account error:&keychainError] && keychainError)
			[DalnyLog append:keychainError.localizedDescription];
	}
	[[ServerStore sharedStore] removeServer:server];
	[self reload];
}

- (void)connect:(id)sender
{
	(void)sender;
	[self connectServer:[self selectedServer]];
}

- (void)connectServer:(DalnyServer*)server
{
	if (!server)
		return;
	/* One window per desktop. xrdp gives a session to the newest connection, so a second window to
	 * the same server, user and colour depth would knock the first one off, and both would keep
	 * reconnecting and knocking each other off. Show the open window instead. */
	for (SessionWindow* existing in _sessions)
	{
		DalnyServer* other = existing.server;
		BOOL same = other == server || [other.identifier isEqualToString:server.identifier] ||
		            ([other.host caseInsensitiveCompare:server.host] == NSOrderedSame && other.port == server.port &&
		             [other.username isEqualToString:server.username] && other.colorDepth == server.colorDepth);
		if (same)
		{
			[existing bringToFront];
			return;
		}
	}
	SessionWindow* session = [[SessionWindow alloc] initWithServer:server];
	[_sessions addObject:session];
	[session showWindow:nil];
}

- (void)configureServerLanguage:(id)sender
{
	DalnyServer* server = [self selectedServer];
	if (!server)
	{
		NSAlert* alert = [NSAlert new];
		alert.messageText = @"Выберите сервер";
		alert.informativeText = @"Выделите сервер в списке или откройте окно его сеанса.";
		[alert runModal];
		return;
	}
	[LanguageSetup runInteractiveForServer:server
	                                window:_window
	                                   log:^(NSString* line) {
		                                   [DalnyLog append:line];
	                                   }];
	server.languageSetup = @"done";
	[[ServerStore sharedStore] save];
}

- (void)sessionFinished:(NSNotification*)notification
{
	[_sessions removeObject:notification.object];
}

- (void)exportServer:(id)sender
{
	DalnyServer* server = [self selectedServer];
	if (!server)
		return;
	NSSavePanel* panel = [NSSavePanel savePanel];
	panel.allowedFileTypes = @[ @"json" ];
	panel.nameFieldStringValue = [NSString stringWithFormat:@"%@.dalny.json", server.displayTitle];
	panel.title = @"Экспорт сервера";
	if ([panel runModal] != NSModalResponseOK)
		return;
	NSData* data = [NSJSONSerialization dataWithJSONObject:[server exportDictionary]
	                                               options:NSJSONWritingPrettyPrinted
	                                                 error:NULL];
	[data writeToURL:panel.URL atomically:YES];
}

- (void)importServer:(id)sender
{
	NSOpenPanel* panel = [NSOpenPanel openPanel];
	panel.allowedFileTypes = @[ @"json" ];
	panel.title = @"Импорт сервера";
	if ([panel runModal] != NSModalResponseOK)
		return;
	NSData* data = [NSData dataWithContentsOfURL:panel.URL];
	id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
	NSDictionary* serverJSON = [json isKindOfClass:[NSDictionary class]] ? json[@"server"] : nil;
	if (![json isKindOfClass:[NSDictionary class]] || ![json[@"kind"] isEqualToString:@"dalny-server"] ||
	    ![serverJSON isKindOfClass:[NSDictionary class]])
	{
		NSAlert* alert = [NSAlert new];
		alert.messageText = @"Это не файл сервера Дальний";
		[alert runModal];
		return;
	}
	DalnyServer* server = [DalnyServer serverFromDictionary:serverJSON newIdentity:YES];
	NSString* problem = server ? [server validationProblem] : @"В файле нет адреса сервера.";
	if (problem)
	{
		[DalnyLog append:[@"Импорт отклонён. " stringByAppendingString:problem]];
		NSAlert* alert = [NSAlert new];
		alert.messageText = @"Файл сервера не принят";
		alert.informativeText =
		    [problem stringByAppendingString:@"\n\nТакой файл мог быть изменён специально. Ничего не добавлено."];
		[alert runModal];
		return;
	}
	NSAlert* review = [NSAlert new];
	review.messageText = @"Добавить сервер из файла?";
	review.informativeText = [NSString
	    stringWithFormat:@"Имя: %@\nАдрес: %@:%ld\nПользователь: %@\nSSH-туннель: %@\nОтпечаток сертификата: %@",
	                     server.displayTitle, server.host, (long)server.port, server.username,
	                     server.sshEnabled
	                         ? [NSString stringWithFormat:@"да, %@@%@:%ld",
	                                                      server.sshUsername.length ? server.sshUsername : server.username,
	                                                      server.effectiveSSHHost, (long)server.sshPort]
	                         : @"нет (соединение без шифрованного туннеля)",
	                     server.certFingerprint.length ? server.certFingerprint : @"нет"];
	[review addButtonWithTitle:@"Добавить"];
	[review addButtonWithTitle:@"Отмена"];
	if ([review runModal] != NSAlertFirstButtonReturn)
		return;
	[[ServerStore sharedStore] addServer:server];
	[self reload];
	NSAlert* alert = [NSAlert new];
	alert.messageText = @"Сервер добавлен";
	alert.informativeText = @"Пароль и секретный ключ в файле не было. Откройте сервер, введите пароль рабочего стола и, если нужен туннель, создайте свой ключ.";
	[alert runModal];
}

- (void)showAbout:(id)sender
{
	NSDictionary* info = [NSBundle mainBundle].infoDictionary;
	NSAlert* alert = [NSAlert new];
	alert.messageText = @"Дальний";
	alert.informativeText = [NSString stringWithFormat:@"Версия %@ (сборка %@).\n\nКлиент удалённого стола для xrdp. Пароли, ключи и токен GitHub лежат в Связке ключей этого Мака и не записываются в список серверов.",
	                                                   info[@"CFBundleShortVersionString"] ?: @"",
	                                                   info[@"CFBundleVersion"] ?: @""];
	[alert runModal];
}

- (void)showJournal:(id)sender
{
	[DalnyLog showWindow];
}

- (void)copyJournal:(id)sender
{
	NSPasteboard* pasteboard = [NSPasteboard generalPasteboard];
	[pasteboard clearContents];
	[pasteboard setString:[DalnyLog text] forType:NSPasteboardTypeString];
}

- (void)checkForUpdates:(id)sender
{
	[Updater checkInteractively];
}

- (void)showSettings:(id)sender
{
	if (!_settingsWindow)
	{
		_settingsWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 520, 220)
		                                             styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
		                                               backing:NSBackingStoreBuffered
		                                                 defer:NO];
		_settingsWindow.title = @"Настройки";
		NSTextField* title = [NSTextField labelWithString:@"Токен GitHub, необязательно"];
		_tokenField = [NSSecureTextField new];
		_tokenField.translatesAutoresizingMaskIntoConstraints = NO;
		_tokenField.placeholderString = @"не нужен для публичного репозитория";
		NSTextField* hint = [NSTextField wrappingLabelWithString:@"Обновления chelekov/dalny качаются без токена. Поле нужно только для приватной копии репозитория, если GitHub ограничил число запросов. Токен не пишется в журнал. Пустое поле стирает сохранённый токен."];
		hint.preferredMaxLayoutWidth = 460;
		NSButton* save = [NSButton buttonWithTitle:@"Сохранить" target:self action:@selector(saveToken:)];
		save.keyEquivalent = @"\r";
		NSButton* check = [NSButton buttonWithTitle:@"Проверить обновления" target:self action:@selector(checkForUpdates:)];
		NSStackView* buttons = [NSStackView stackViewWithViews:@[ check, save ]];
		buttons.orientation = NSUserInterfaceLayoutOrientationHorizontal;
		buttons.spacing = 8;
		NSStackView* stack = [NSStackView stackViewWithViews:@[ title, _tokenField, hint, buttons ]];
		stack.orientation = NSUserInterfaceLayoutOrientationVertical;
		stack.alignment = NSLayoutAttributeLeading;
		stack.spacing = 8;
		stack.edgeInsets = NSEdgeInsetsMake(16, 16, 16, 16);
		stack.translatesAutoresizingMaskIntoConstraints = NO;
		[_tokenField.widthAnchor constraintEqualToConstant:460].active = YES;
		[_settingsWindow.contentView addSubview:stack];
		[NSLayoutConstraint activateConstraints:@[
			[stack.leadingAnchor constraintEqualToAnchor:_settingsWindow.contentView.leadingAnchor],
			[stack.trailingAnchor constraintEqualToAnchor:_settingsWindow.contentView.trailingAnchor],
			[stack.topAnchor constraintEqualToAnchor:_settingsWindow.contentView.topAnchor]
		]];
	}
	NSError* error = nil;
	_tokenField.stringValue = [Keychain secretForAccount:[Updater tokenAccount] error:&error] ?: @"";
	if (error)
		[DalnyLog append:error.localizedDescription];
	[_settingsWindow center];
	[_settingsWindow makeKeyAndOrderFront:nil];
}

- (void)saveToken:(id)sender
{
	[_settingsWindow endEditingFor:nil];
	[_tokenField validateEditing];
	NSString* token = [_tokenField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	NSError* error = nil;
	BOOL ok = token.length == 0 ? [Keychain deleteAccount:[Updater tokenAccount] error:&error]
	                            : [Keychain setSecret:token account:[Updater tokenAccount] error:&error];
	NSString* message = ok ? (token.length == 0 ? @"Токен удалён из Связки ключей." : @"Токен записан в Связку ключей.")
	                       : (error.localizedDescription ?: @"Связка ключей не приняла токен.");
	[DalnyLog append:message];
	NSAlert* alert = [NSAlert new];
	alert.messageText = ok ? @"Настройки" : @"Не удалось сохранить токен";
	alert.informativeText = message;
	[alert addButtonWithTitle:@"Хорошо"];
	[alert runModal];
}


- (void)openRequestedServerFromArguments
{
	NSArray<NSString*>* args = [NSProcessInfo processInfo].arguments;
	for (NSUInteger i = 0; i + 1 < args.count; i++)
	{
		if ([args[i] isEqualToString:@"--open-server"])
		{
			DalnyServer* server = [[ServerStore sharedStore] serverWithIdentifier:args[i + 1]];
			if (server)
				[self connectServer:server];
			break;
		}
	}
}

- (void)application:(NSApplication*)application openURLs:(NSArray<NSURL*>*)urls
{
	(void)application;
	for (NSURL* url in urls)
	{
		if (![[url.scheme lowercaseString] isEqualToString:@"dalny"])
			continue;
		NSString* action = [url.host lowercaseString];
		if (![action isEqualToString:@"add"])
			continue;
		NSURLComponents* comps = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
		DalnyServer* server = [DalnyServer newServer];
		for (NSURLQueryItem* item in comps.queryItems)
		{
			NSString* k = item.name.lowercaseString;
			NSString* v = item.value ?: @"";
			/* Passwords and secrets in dalny:// links are strictly ignored. */
			if ([k isEqualToString:@"name"])
				server.name = v;
			else if ([k isEqualToString:@"host"])
				server.host = v;
			else if ([k isEqualToString:@"user"] || [k isEqualToString:@"username"])
				server.username = v;
			else if (([k isEqualToString:@"port"] || [k isEqualToString:@"rdp_port"]) && v.integerValue > 0)
				server.port = v.integerValue;
			else if ([k isEqualToString:@"ssh_port"] && v.integerValue > 0)
				server.sshPort = v.integerValue;
			else if ([k isEqualToString:@"method"])
			{
				NSString* m = v.lowercaseString;
				if ([m isEqualToString:@"auto"] || [m isEqualToString:@"ssh"] || [m isEqualToString:@"direct"])
				{
					server.connectMode = m;
					server.sshEnabled = ![m isEqualToString:@"direct"];
				}
			}
		}
		/* Open the editor pre-filled; nothing is saved until the user clicks Save. */
		[_window makeKeyAndOrderFront:nil];
		[self openEditor:server];
		break;
	}
}

- (BOOL)applicationShouldHandleReopen:(NSApplication*)sender hasVisibleWindows:(BOOL)flag
{
	if (!flag)
		[_window makeKeyAndOrderFront:nil];
	return YES;
}

@end
