#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

enum { DalnySSHErrorKeyOnly = 6 };

@interface SSHClient : NSObject
@property(nonatomic, readonly) int localPort;
@property(nonatomic, readonly) BOOL running;

+ (NSURL*)knownHostsURL;
+ (BOOL)knownHostsContainsHost:(NSString*)host port:(int)port;
+ (BOOL)stderrIndicatesKeyOnly:(NSString*)stderrText;
+ (NSString*)authorizedKeysCommandForPublicKey:(NSString*)publicKey;
+ (BOOL)testKeyAuthHost:(NSString*)host port:(int)port username:(NSString*)username keyPEM:(NSString*)keyPEM error:(NSError* _Nullable* _Nullable)error;
/* Deletes key and password files a crashed or killed copy left in $TMPDIR/dalny. Call once at launch,
 * before any session starts. */
+ (void)removeLeftoverFiles;
/* nil when the private key derives the given public key; otherwise a short Russian explanation
 * for the journal (never contains key material). */
+ (nullable NSString*)privateKey:(NSString*)privateKey matchesPublicKey:(NSString*)publicKey;

+ (BOOL)generateEd25519PublicKey:(NSString* _Nullable* _Nullable)publicKey
                      privateKey:(NSString* _Nullable* _Nullable)privateKey
                           error:(NSError* _Nullable* _Nullable)error;

- (BOOL)startHost:(NSString*)host
             port:(int)port
         username:(NSString*)username
       remotePort:(int)remotePort
           keyPEM:(nullable NSString*)keyPEM
         password:(nullable NSString*)password
          askHost:(BOOL (^)(NSString* fingerprint, BOOL changed))askHost
              log:(void (^)(NSString* line))log
            error:(NSError* _Nullable* _Nullable)error;

- (void)stop;
/* Tunnel still running? Also forwards new ssh stderr lines to the log. NO once ssh has exited. */
- (BOOL)checkAlive;

+ (BOOL)installPublicKey:(NSString*)publicKey
                    host:(NSString*)host
                    port:(int)port
                username:(NSString*)username
                password:(NSString*)password
                 askHost:(BOOL (^)(NSString* fingerprint, BOOL changed))askHost
                     log:(void (^)(NSString* line))log
                   error:(NSError* _Nullable* _Nullable)error;

/* Runs a POSIX sh script on the server as the SSH user (no sudo). Key or password auth, same
 * known_hosts rules as the tunnel. Returns stdout and stderr together, or nil on an SSH failure. */
+ (nullable NSString*)runScript:(NSString*)script
                           host:(NSString*)host
                           port:(int)port
                       username:(NSString*)username
                         keyPEM:(nullable NSString*)keyPEM
                       password:(nullable NSString*)password
                        askHost:(BOOL (^)(NSString* fingerprint, BOOL changed))askHost
                            log:(void (^)(NSString* line))log
                          error:(NSError* _Nullable* _Nullable)error;
@end

NS_ASSUME_NONNULL_END
