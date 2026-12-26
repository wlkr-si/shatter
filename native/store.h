#import "bridge.h"

NSDictionary *ShatterStoreProfile(NSDictionary *source, NSDictionary *input, NSError **error);
void ShatterOpenStore(void);
NSString *ShatterSealStore(NSString *scope, NSDictionary *values, NSDictionary *input, NSError **error);
NSDictionary *ShatterReadStore(NSString *scope, NSString *reference, NSError **error);
NSDictionary *ShatterStorageHTTP(NSURLRequest *request, NSData *body, NSString *identifier, double seconds, NSError **error);
NSString *ShatterEncode(NSString *value);
NSString *ShatterOrigin(NSURL *url);
BOOL ShatterCredentialValue(NSString *value);
