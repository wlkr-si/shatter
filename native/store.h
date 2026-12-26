#import "bridge.h"

NSDictionary *ShatterStoreProfile(NSDictionary *source, NSDictionary *input, ShatterError error);
void ShatterOpenStore(void);
NSString *ShatterSealStore(NSString *scope, NSDictionary *values, NSDictionary *input, ShatterError error);
NSDictionary *ShatterReadStore(NSString *scope, NSString *reference, ShatterError error);
NSDictionary *ShatterStorageHTTP(NSURLRequest *request, NSData *body, NSString *identifier, double seconds, ShatterError error);
NSString *ShatterEncode(NSString *value);
NSString *ShatterOrigin(NSURL *url);
NSXMLDocument *ShatterXML(NSString *text);
BOOL ShatterCredentialValue(NSString *value);
BOOL ShatterTransferCancelled(NSString *identifier);
BOOL ShatterFilmClientGone(NSDictionary *input);
