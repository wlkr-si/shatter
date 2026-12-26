#import "store.h"
#import "image.h"
#import <CommonCrypto/CommonCrypto.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static BOOL Plain(NSString *text) {
  return [text isKindOfClass:NSString.class] && text.length <= 2048 &&
    [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound &&
    ![text containsString:@"{shatter-"] && ![text containsString:@"\\"];
}

static BOOL PublicPath(NSString *path) {
  for (NSString *part in path.pathComponents) {
    if ([part isEqual:@"."] || [part isEqual:@".."] || ShatterCredentialValue(part)) return NO;
  }
  return YES;
}

static BOOL Link(NSString *text) {
  NSArray *parts = [text componentsSeparatedByString:@"{key}"];
  if (parts.count != 2 || ![[parts.firstObject componentsSeparatedByString:@"://"].lastObject containsString:@"/"]) return NO;
  NSString *example = [text stringByReplacingOccurrencesOfString:@"{key}" withString:@"object"];
  NSURLComponents *url = [NSURLComponents componentsWithString:example];
  return PublicPath(url.path) && !url.user && !url.password && !url.query && !url.fragment && url.host.length &&
    ([url.scheme isEqual:@"https"] || ([url.scheme isEqual:@"http"] && [url.host isEqual:@"127.0.0.1"])) &&
    [url.path containsString:@"object"] && [NSURL URLWithString:example encodingInvalidCharacters:NO] != nil;
}

static NSString *Scope(NSDictionary *spec) {
  return [NSString stringWithFormat:@"store|%@|%@|%@|%@", spec[@"Storage"], spec[@"StoreID"], spec[@"Endpoint"], spec[@"Region"] ?: @""];
}

static NSString *EncodePath(NSString *path) {
  NSMutableArray *parts = [NSMutableArray array];
  for (NSString *part in [path componentsSeparatedByString:@"/"]) [parts addObject:ShatterEncode(part)];
  return [parts componentsJoinedByString:@"/"];
}

static NSDictionary *HTTPProfile(NSMutableDictionary *spec, NSDictionary *source, NSDictionary *input, ShatterError error) {
  BOOL s3 = [spec[@"Storage"] isEqual:@"s3"];
  NSURLComponents *url = [NSURLComponents componentsWithString:spec[@"Endpoint"] ?: @""];
  NSString *path = url.path;
  if (!ShatterOrigin(url.URL) || url.query || url.fragment || !path ||
      !PublicPath(path) ||
      [path containsString:@"//"] || !Plain(path) || [url.percentEncodedPath.lowercaseString containsString:@"%2f"]) {
    return ShatterFail(error, @"usage", @"Use a fixed HTTPS Endpoint without credentials, query or fragment.");
  }
  url.scheme = url.scheme.lowercaseString;
  url.host = url.host.lowercaseString;
  if (url.port && (url.port.integerValue < 1 || url.port.integerValue > 65535)) return ShatterFail(error, @"usage", @"Check the endpoint port.");
  if ([url.port isEqual:@443] && [url.scheme isEqual:@"https"]) url.port = nil;
  if ([url.port isEqual:@80] && [url.scheme isEqual:@"http"]) url.port = nil;
  if ([path hasSuffix:@"/"]) path = [path substringToIndex:path.length - 1];
  url.percentEncodedPath = EncodePath(path);
  spec[@"Endpoint"] = url.string;
  NSString *type = source[@"ContentType"];
  if (type) {
    if (!Plain(type) || [type rangeOfString:@"^[a-zA-Z0-9.+_-]+/[a-zA-Z0-9.+_-]+$" options:NSRegularExpressionSearch].location == NSNotFound) {
      return ShatterFail(error, @"usage", @"Give a ContentType such as image/png.");
    }
    spec[@"ContentType"] = type;
  }
  NSDictionary *values = nil;
  if (s3) {
    NSString *region = source[@"Region"] ?: @"us-east-1";
    NSNumber *expires = source[@"Expires"] ?: @0;
    if (!Plain(region) || [region rangeOfString:@"^[a-z0-9-]{1,64}$" options:NSRegularExpressionSearch].location == NSNotFound ||
        ![expires isKindOfClass:NSNumber.class] || expires.doubleValue != expires.integerValue ||
        expires.integerValue < 0 || expires.integerValue > 604800 || (expires.integerValue && spec[@"Link"])) {
      return ShatterFail(error, @"usage", @"Check Region and choose a public Link or Expires from 1 to 604800 seconds.");
    }
    NSString *bucket = source[@"RenameBucket"];
    if (bucket) {
      if (!Plain(bucket) || [bucket rangeOfString:@"^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$" options:NSRegularExpressionSearch].location == NSNotFound) {
        return ShatterFail(error, @"usage", @"Give the bucket name only for a server supporting RenameObject.");
      }
      spec[@"RenameBucket"] = bucket;
    }
    spec[@"Region"] = region;
    spec[@"Expires"] = expires;
    NSString *access = source[@"AccessKey"], *secret = source[@"SecretKey"];
    if (!Plain(access) || [access rangeOfString:@"^[A-Za-z0-9_.-]{1,256}$" options:NSRegularExpressionSearch].location == NSNotFound ||
        !Plain(secret) || !secret.length) return ShatterFail(error, @"usage", @"Pipe an S3 AccessKey and SecretKey with the profile.");
    values = @{@"AccessKey":access, @"SecretKey":secret};
  } else if (source[@"Authorization"]) {
    NSString *auth = source[@"Authorization"];
    if (!Plain(auth) || !auth.length) return ShatterFail(error, @"usage", @"Pipe a WebDAV Authorization value on one line.");
    values = @{@"Authorization":auth};
  }
  if (values) {
    if (![input[@"source"] length]) return ShatterFail(error, @"usage", @"Pipe credentials through uploader import - --id ID.");
    NSMutableArray *privateValues = [values.allValues mutableCopy];
    if (values[@"Authorization"]) [privateValues addObject:[values[@"Authorization"] componentsSeparatedByString:@" "].lastObject];
    for (NSString *value in privateValues) {
      if (value.length < 8) continue;
      for (id field in spec.allValues) {
        if ([field isKindOfClass:NSString.class] && ([field containsString:value] || [field containsString:ShatterEncode(value)])) {
          return ShatterFail(error, @"refused", @"Remove credentials from the public storage settings.");
        }
      }
    }
    NSString *ref = ShatterSealStore(Scope(spec), values, input, error);
    if (!ref) return nil;
    spec[@"Credential"] = ref;
  }
  return @{@"spec":spec};
}

static NSData *Bytes(NSString *text) { return [text dataUsingEncoding:NSUTF8StringEncoding]; }

static NSString *Hex(const unsigned char *digest) {
  char chars[CC_SHA256_DIGEST_LENGTH * 2];
  const char *digits = "0123456789abcdef";
  for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; ++i) {
    chars[2*i] = digits[digest[i] >> 4];
    chars[2*i+1] = digits[digest[i] & 15];
  }
  return [[NSString alloc] initWithBytes:chars length:sizeof(chars) encoding:NSASCIIStringEncoding];
}

static NSString *Hash(NSData *bytes) {
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(bytes.bytes, (CC_LONG)bytes.length, digest);
  return Hex(digest);
}

static NSData *MAC(NSData *key, NSString *text) {
  NSData *data = Bytes(text);
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CCHmac(kCCHmacAlgSHA256, key.bytes, key.length, data.bytes, data.length, digest);
  return [NSData dataWithBytes:digest length:sizeof(digest)];
}

static NSString *Timestamp(void) {
  NSDateFormatter *format = [NSDateFormatter new];
  format.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  format.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
  format.dateFormat = @"yyyyMMdd'T'HHmmss'Z'";
  return [format stringFromDate:NSDate.date];
}

static void Sign(NSMutableURLRequest *request, NSData *body, NSDictionary *spec, NSDictionary *values, NSString *stamp) {
  BOOL link = body == nil;
  NSURLComponents *url = [NSURLComponents componentsWithURL:request.URL resolvingAgainstBaseURL:NO];
  NSString *host = url.port ? [NSString stringWithFormat:@"%@:%@", url.host, url.port] : url.host;
  NSString *day = [stamp substringToIndex:8];
  NSString *region = spec[@"Region"];
  NSString *scope = [NSString stringWithFormat:@"%@/%@/s3/aws4_request", day, region];
  NSString *credential = [NSString stringWithFormat:@"%@/%@", values[@"AccessKey"], scope];
  NSString *payload = link ? @"UNSIGNED-PAYLOAD" : Hash(body);
  NSString *query = url.percentEncodedQuery ?: @"";
  NSMutableDictionary *headers = [@{@"host":host} mutableCopy];
  if (link) {
    query = [NSString stringWithFormat:@"X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=%@&X-Amz-Date=%@&X-Amz-Expires=%@&X-Amz-SignedHeaders=host", ShatterEncode(credential), stamp, spec[@"Expires"]];
  } else {
    headers[@"x-amz-content-sha256"] = payload;
    headers[@"x-amz-date"] = stamp;
    NSString *source = [request valueForHTTPHeaderField:@"x-amz-rename-source"];
    if (source) headers[@"x-amz-rename-source"] = source;
    if ([request valueForHTTPHeaderField:@"Content-Type"]) headers[@"content-type"] = [request valueForHTTPHeaderField:@"Content-Type"];
    [request setValue:payload forHTTPHeaderField:@"x-amz-content-sha256"];
    [request setValue:stamp forHTTPHeaderField:@"x-amz-date"];
  }
  NSArray *keys = [headers.allKeys sortedArrayUsingSelector:@selector(compare:)];
  NSString *names = [keys componentsJoinedByString:@";"];
  NSMutableString *lines = [NSMutableString string];
  for (NSString *key in keys) [lines appendFormat:@"%@:%@\n", key, headers[key]];
  NSString *canonical = [@[request.HTTPMethod, url.percentEncodedPath, query, lines, names, payload] componentsJoinedByString:@"\n"];
  NSString *string = [@[@"AWS4-HMAC-SHA256", stamp, scope, Hash(Bytes(canonical))] componentsJoinedByString:@"\n"];
  NSData *key = Bytes([@"AWS4" stringByAppendingString:values[@"SecretKey"]]);
  for (NSString *part in @[day, region, @"s3", @"aws4_request"]) key = MAC(key, part);
  NSString *signature = Hex(MAC(key, string).bytes);
  if (link) {
    url.percentEncodedQuery = [query stringByAppendingFormat:@"&X-Amz-Signature=%@", signature];
    request.URL = url.URL;
  } else {
    NSString *auth = [NSString stringWithFormat:@"AWS4-HMAC-SHA256 Credential=%@, SignedHeaders=%@, Signature=%@", credential, names, signature];
    [request setValue:auth forHTTPHeaderField:@"Authorization"];
  }
}

static NSDictionary *HTTPStore(NSDictionary *input, ShatterError error) {
  NSDictionary *spec = input[@"spec"];
  NSString *key = input[@"key"];
  NSString *method = input[@"method"];
  BOOL s3 = [spec[@"Storage"] isEqual:@"s3"];
  NSString *target = [spec[@"Endpoint"] stringByAppendingFormat:@"/%@", EncodePath(key)];
  NSURL *url = [NSURL URLWithString:target encodingInvalidCharacters:NO];
  if (!ShatterOrigin(url) || ![ShatterOrigin(url) isEqual:ShatterOrigin([NSURL URLWithString:spec[@"Endpoint"]])]) {
    return ShatterFail(error, @"permission", @"Check the storage endpoint.");
  }
  NSDictionary *values = nil;
  if (s3 || spec[@"Credential"]) {
    values = ShatterReadStore(Scope(spec), spec[@"Credential"], error);
    if (!values) return nil;
  }
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
  request.HTTPMethod = method;
  if (s3 && [method isEqual:@"GET"]) {
    NSString *stamp = input[@"stamp"];
    if (![spec[@"Expires"] integerValue] || stamp.length != 16 ||
        [stamp rangeOfString:@"^[0-9]{8}T[0-9]{6}Z$" options:NSRegularExpressionSearch].location == NSNotFound) {
      return ShatterFail(error, @"usage", @"Check the signed link expiry and timestamp.");
    }
    Sign(request, nil, spec, values, stamp);
    return @{@"url":request.URL.absoluteString};
  }
  NSData *body = NSData.data;
  if ([method isEqual:@"PUT"]) {
    NSString *file = input[@"file"];
    NSDictionary *info = [NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if (!file.isAbsolutePath || ![info.fileType isEqual:NSFileTypeRegular] || info.fileSize > 128*1024*1024) {
      return ShatterFail(error, @"refused", @"Choose a regular storage upload up to 128 MB.");
    }
    body = [NSData dataWithContentsOfFile:file options:NSDataReadingUncached error:nil];
    if (!body || body.length > 128*1024*1024) return ShatterFail(error, @"failed", @"Could not read the storage upload.");
    NSString *type = spec[@"ContentType"] ?: [UTType typeWithFilenameExtension:key.pathExtension].preferredMIMEType ?: @"application/octet-stream";
    [request setValue:type forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"*" forHTTPHeaderField:@"If-None-Match"];
  } else if (![method isEqual:@"DELETE"] && (s3 || ![method isEqual:@"MKCOL"])) {
    return ShatterFail(error, @"usage", @"Unknown storage method.");
  }
  NSString *stamp = Timestamp();
  if (s3) Sign(request, body, spec, values, stamp);
  else if (values) [request setValue:values[@"Authorization"] forHTTPHeaderField:@"Authorization"];
  double seconds = [input[@"timeout"] doubleValue];
  if (!isfinite(seconds) || seconds <= 0 || seconds > 120) return ShatterFail(error, @"timeout", @"Storage request timed out.");
  NSDictionary *reply = ShatterStorageHTTP(request, body, input[@"transfer"], seconds, error);
  if (!reply || ![method isEqual:@"PUT"]) return reply;
  NSMutableDictionary *result = [reply mutableCopy];
  if ([spec[@"Expires"] integerValue]) [result addEntriesFromDictionary:@{@"stamp":stamp, @"expires":spec[@"Expires"]}];
  if (reply[@"sent"] && (!s3 || [reply[@"sent"] unsignedLongLongValue] >= body.length)) result[@"unconfirmed"] = @YES;
  return result;
}

static BOOL FTPKind(NSString *kind) {
  return [kind isEqual:@"ftp"] || [kind isEqual:@"ftps"];
}

static NSString *FTPScope(NSDictionary *spec) {
  NSString *scope = [NSString stringWithFormat:@"%@|%@|%@|%@|%@", Scope(spec), spec[@"Host"], spec[@"Port"], spec[@"AllowInsecure"], spec[@"NoOverwrite"]];
  return spec[@"TLSMode"] ? [scope stringByAppendingFormat:@"|%@",spec[@"TLSMode"]] : scope;
}

static NSDictionary *FTPProfile(NSMutableDictionary *profile, NSDictionary *source, NSDictionary *input, ShatterError error) {
  NSString *host = profile[@"Host"], *user = source[@"Username"], *password = source[@"Password"];
  BOOL plain = [profile[@"Storage"] isEqual:@"ftp"];
  NSString *mode = source[@"TLSMode"];
  if (mode && (plain || (![mode isEqual:@"explicit"] && ![mode isEqual:@"implicit"])))
    return ShatterFail(error, @"usage", @"For FTPS set TLSMode to explicit or implicit.");
  NSNumber *port = source[@"Port"] ?: (plain || [mode isEqual:@"explicit"] ? @21 : @990);
  if (plain && source[@"AllowInsecure"] != (__bridge id)kCFBooleanTrue) {
    return ShatterFail(error, @"refused", @"FTP is not private. Use FTPS or choose AllowInsecure true to send your password and files in plain text.");
  }
  if (!host.length || host.length > 253 || [host rangeOfString:@"^[A-Za-z0-9][A-Za-z0-9.-]*$" options:NSRegularExpressionSearch].location == NSNotFound ||
      ![port isKindOfClass:NSNumber.class] || port.integerValue < 1 || port.integerValue > 65535 || port.doubleValue != port.integerValue ||
      !PublicPath(profile[@"Folder"]) || !PublicPath(profile[@"Endpoint"]) || [profile[@"Endpoint"] containsString:@"//"]) {
    return ShatterFail(error, @"usage", @"Give a plain FTP Host, Port and absolute Endpoint.");
  }
  if (![input[@"source"] length] || !Plain(user) || !user.length || [user containsString:@":"] || !Plain(password) || !password.length) {
    return ShatterFail(error, @"usage", @"Pipe the FTP Username and Password through uploader import - --id ID.");
  }
  if ([user isEqual:@"REPLACE_CREDENTIAL"] || [password isEqual:@"REPLACE_CREDENTIAL"]) {
    return ShatterFail(error, @"permission", @"Replace the omitted FTP username and password before importing.");
  }
  for (NSString *field in profile.allValues) {
    if ([field containsString:password] || [field containsString:ShatterEncode(password)]) {
      return ShatterFail(error, @"refused", @"Remove the password from public settings.");
    }
  }
  if (!plain) profile[@"TLSMode"] = mode ?: (port.integerValue == 21 ? @"explicit" : @"implicit");
  profile[@"Port"] = port;
  profile[@"AllowInsecure"] = @(plain);
  BOOL kept = source[@"NoOverwrite"] == (__bridge id)kCFBooleanTrue;
  profile[@"NoOverwrite"] = @(kept);
  NSString *ref = ShatterSealStore(FTPScope(profile), @{@"Username":user, @"Password":password}, input, error);
  if (!ref) return nil;
  profile[@"Credential"] = ref;
  return @{@"spec":profile};
}

static NSDictionary *FTPListing(NSData *reply, NSDictionary *values) {
  NSString *lines = [[NSString alloc] initWithData:reply encoding:NSUTF8StringEncoding];
  if (!lines || [lines containsString:values[@"Password"]] || [lines containsString:ShatterEncode(values[@"Password"])])
    return @{@"code":@"refused", @"error":@"Cannot display this FTP listing."};
  return @{@"listing":lines};
}

@interface ShatterFTPS : NSObject <NSURLSessionStreamDelegate>
@property(nonatomic) NSDictionary *input;
@property(nonatomic) NSURLSession *session;
@property(nonatomic) NSURLSessionStreamTask *control;
@property(nonatomic) NSString *lastLine;
@property(nonatomic) NSString *pending;
@property(nonatomic) NSDictionary *failure;
@property(nonatomic) NSTimeInterval deadline;
@property(nonatomic) BOOL sent;
@end

@implementation ShatterFTPS
- (void)URLSession:(NSURLSession *)session didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))finish {
  SecTrustRef trust = challenge.protectionSpace.serverTrust;
  NSString *ca = _input[@"ca"];
  if (!trust || ![challenge.protectionSpace.authenticationMethod isEqual:NSURLAuthenticationMethodServerTrust]) {
    finish(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
    return;
  }
  if (!ca || ![_input[@"spec"][@"Host"] isEqual:@"127.0.0.1"]) {
    if (SecTrustEvaluateWithError(trust, NULL)) finish(NSURLSessionAuthChallengePerformDefaultHandling, nil);
    else finish(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
    return;
  }
  NSString *pem = [NSString stringWithContentsOfFile:ca encoding:NSASCIIStringEncoding error:nil];
  pem = [[pem stringByReplacingOccurrencesOfString:@"-----BEGIN CERTIFICATE-----" withString:@""]
    stringByReplacingOccurrencesOfString:@"-----END CERTIFICATE-----" withString:@""];
  NSData *der = pem ? [[NSData alloc] initWithBase64EncodedString:pem options:NSDataBase64DecodingIgnoreUnknownCharacters] : nil;
  id anchor = der ? CFBridgingRelease(SecCertificateCreateWithData(NULL, (__bridge CFDataRef)der)) : nil;
  id policy = CFBridgingRelease(SecPolicyCreateSSL(true, CFSTR("127.0.0.1")));
  BOOL valid = anchor && SecTrustSetPolicies(trust, (__bridge CFTypeRef)policy) == errSecSuccess &&
    SecTrustSetAnchorCertificates(trust, (__bridge CFArrayRef)@[anchor]) == errSecSuccess &&
    SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess && SecTrustEvaluateWithError(trust, NULL);
  if (valid) finish(NSURLSessionAuthChallengeUseCredential, [NSURLCredential credentialForTrust:trust]);
  else finish(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
}

- (NSDictionary *)fail:(NSString *)code message:(NSString *)message {
  if (!_failure) _failure = @{@"code":code, @"error":message};
  if (!_sent) return _failure;
  NSMutableDictionary *result = [_failure mutableCopy];
  result[@"unconfirmed"] = @YES;
  return result;
}

- (BOOL)ready {
  if (ShatterTransferCancelled(_input[@"transfer"]) || ShatterFilmClientGone(_input))
    [self fail:@"refused" message:@"The FTPS request was canceled."];
  if (NSProcessInfo.processInfo.systemUptime >= _deadline)
    [self fail:@"timeout" message:@"The FTPS request timed out."];
  return !_failure;
}

- (BOOL)wait:(dispatch_semaphore_t)done {
  while ([self ready]) {
    if (!dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC))) return YES;
  }
  return NO;
}

- (BOOL)write:(NSData *)bytes to:(NSURLSessionStreamTask *)task {
  if (![self ready]) return NO;
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block BOOL ok = NO;
  [task writeData:bytes timeout:10 completionHandler:^(NSError *error) {
    ok = !error;
    dispatch_semaphore_signal(done);
  }];
  if ([self wait:done] && ok) return YES;
  [self fail:@"permission" message:task == _control ? @"FTPS could not verify or keep the TLS connection." : @"FTPS requires TLS on the data connection."];
  return NO;
}

- (NSData *)read:(NSURLSessionStreamTask *)task end:(BOOL *)end {
  if (![self ready]) return nil;
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block NSData *bytes;
  __block BOOL eof = NO;
  [task readDataOfMinLength:1 maxLength:65536 timeout:(task == _control ? 0 : 10) completionHandler:^(NSData *data, BOOL closed, NSError *error) {
    eof = closed;
    if (!error) bytes = data ?: NSData.data;
    dispatch_semaphore_signal(done);
  }];
  if (![self wait:done] || !bytes || (!bytes.length && !eof)) {
    [self fail:@"permission" message:task == _control ? @"FTPS could not verify or keep the TLS connection." : @"FTPS requires TLS on the data connection."];
    return nil;
  }
  *end = eof;
  return bytes;
}

- (NSInteger)command:(NSString *)command {
  if (command && ![self write:Bytes([command stringByAppendingString:@"\r\n"]) to:_control]) return 0;
  NSString *text = _pending ?: @"";
  _pending = nil;
  while (text.length <= 65536) {
    if (text.length >= 4) {
      if ([text rangeOfString:@"^[1-5][0-9]{2}[ -]" options:NSRegularExpressionSearch].location != 0) break;
      NSString *code = [text substringToIndex:3];
      NSUInteger start = 0;
      if ([text characterAtIndex:3] == '-') {
        NSRange last = [text rangeOfString:[NSString stringWithFormat:@"\r\n%@ ",code]];
        start = last.location == NSNotFound ? text.length : last.location + 2;
      }
      NSRange stop = [text rangeOfString:@"\r\n" options:0 range:NSMakeRange(start,text.length-start)];
      if (stop.location != NSNotFound) {
        _lastLine = [text substringWithRange:NSMakeRange(start,stop.location-start)];
        if (NSMaxRange(stop) < text.length) {
          if (code.integerValue != 125 && code.integerValue != 150) break;
          _pending = [text substringFromIndex:NSMaxRange(stop)];
        }
        return code.integerValue;
      }
    }
    BOOL end = NO;
    NSData *chunk = [self read:_control end:&end];
    if (!chunk || end) break;
    text = [text stringByAppendingString:[[NSString alloc] initWithData:chunk encoding:NSISOLatin1StringEncoding]];
  }
  [self fail:@"permission" message:@"The FTPS server dropped TLS or sent an invalid reply."];
  return 0;
}

- (NSInteger)passivePort {
  NSInteger status = [self command:@"EPSV"];
  if (status == 229) {
    NSRange range = [_lastLine rangeOfString:@"\\(\\|\\|\\|[0-9]{1,5}\\|\\)" options:NSRegularExpressionSearch];
    if (range.location != NSNotFound) return [_lastLine substringFromIndex:range.location+4].integerValue;
  } else if (status >= 500 && [self command:@"PASV"] == 227) {
    NSRange range = [_lastLine rangeOfString:@"\\(([0-9]{1,3},){5}[0-9]{1,3}\\)" options:NSRegularExpressionSearch];
    if (range.location != NSNotFound) {
      NSArray *parts = [[_lastLine substringWithRange:range] componentsSeparatedByString:@","];
      NSInteger high = [parts[4] integerValue], low = [parts[5] integerValue];
      if (high < 256 && low < 256) return high * 256 + low;
    }
  }
  return 0;
}

- (NSDictionary *)transfer:(NSString *)path login:(NSDictionary *)login {
  NSDictionary *spec = _input[@"spec"];
  NSString *action = _input[@"action"], *file = _input[@"file"];
  BOOL upload = [action isEqual:@"put"], list = [action isEqual:@"list"];
  if ([self command:@"TYPE I"] != 200) return [self fail:@"failed" message:@"FTPS needs binary transfers."];
  if (upload) {
    NSString *folder = path.stringByDeletingLastPathComponent;
    if ([self command:[@"CWD " stringByAppendingString:folder]] == 550) {
      NSString *prefix = @"";
      for (NSString *part in folder.pathComponents) {
        if ([part isEqual:@"/"]) continue;
        prefix = [prefix stringByAppendingFormat:@"/%@",part];
        if ([self command:[@"CWD " stringByAppendingString:prefix]] == 550 &&
            [self command:[@"MKD " stringByAppendingString:prefix]] / 100 != 2)
          return [self fail:@"failed" message:@"Could not create the FTPS upload folder."];
      }
    }
  }
  NSUInteger limit = list ? 4194304 : 134217728;
  long long expected = -1;
  if (!upload && !list && [self command:[@"SIZE " stringByAppendingString:path]] == 213) {
    expected = [_lastLine substringFromIndex:4].longLongValue;
    if (expected > (long long)limit) return [self fail:@"refused" message:@"Choose a file up to 128 MB."];
  }
  NSInteger port = [self passivePort];
  if (port < 1 || port > 65535) return [self fail:@"failed" message:@"The FTPS server did not offer a passive port."];
  NSURLSessionStreamTask *data = [_session streamTaskWithHostName:spec[@"Host"] port:port];
  [data resume];
  [data startSecureConnection];
  NSString *verb = list ? @"MLSD " : upload ? @"STOR " : @"RETR ";
  NSInteger status = [self command:[verb stringByAppendingString:path]];
  if (status != 125 && status != 150) return [self fail:@"failed" message:@"The FTPS server refused the transfer."];
  NSMutableData *reply = NSMutableData.data;
  if (upload) {
    _sent = YES;
    NSFileHandle *source = [NSFileHandle fileHandleForReadingAtPath:file];
    NSUInteger total = 0;
    while (YES) {
      @autoreleasepool {
        NSError *error = nil;
        NSData *chunk = [source readDataUpToLength:65536 error:&error];
        if (!source || error || total + chunk.length > limit) return [self fail:@"refused" message:@"Choose a readable file up to 128 MB."];
        if (!chunk.length) break;
        if (![self write:chunk to:data]) return [self fail:@"permission" message:@"FTPS requires TLS on the data connection."];
        total += chunk.length;
      }
    }
  } else {
    BOOL end = NO;
    while (!end) {
      @autoreleasepool {
        NSData *chunk = [self read:data end:&end];
        if (!chunk) return [self fail:@"permission" message:@"FTPS requires TLS on the data connection."];
        if (reply.length + chunk.length > limit) return [self fail:@"refused" message:@"The FTPS result is too large."];
        [reply appendData:chunk];
      }
    }
  }
  [data closeWrite];
  [data closeRead];
  NSInteger final = [self command:nil];
  if ((final != 226 && final != 250) || (expected >= 0 && (long long)reply.length != expected))
    return [self fail:@"failed" message:@"The FTPS transfer did not finish."];
  if (list) return FTPListing(reply, login);
  if (!upload && ![reply writeToFile:file options:NSDataWritingWithoutOverwriting error:nil])
    return [self fail:@"failed" message:@"Could not stage the FTPS file."];
  return @{@"changed":@YES};
}

- (NSDictionary *)run:(NSDictionary *)input path:(NSString *)path root:(NSString *)root login:(NSDictionary *)login {
  _input = input;
  _deadline = NSProcessInfo.processInfo.systemUptime + [input[@"timeout"] doubleValue];
  NSDictionary *spec = input[@"spec"];
  NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  config.connectionProxyDictionary = @{};
  config.URLCredentialStorage = nil;
  _session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
  @try {
    _control = [_session streamTaskWithHostName:spec[@"Host"] port:[spec[@"Port"] integerValue]];
    BOOL upgrade = [spec[@"TLSMode"] isEqual:@"explicit"];
    [_control resume];
    if (!upgrade) [_control startSecureConnection];
    if ([self command:nil] != 220) return [self fail:@"permission" message:@"The FTPS server refused the connection."];
    if (upgrade) {
      if ([self command:@"AUTH TLS"] != 234) return [self fail:@"permission" message:@"The server refused FTPS AUTH TLS. No login was sent."];
      [_control startSecureConnection];
    }
    if ([self command:@"PBSZ 0"] != 200 || [self command:@"PROT P"] != 200)
      return [self fail:@"permission" message:@"FTPS needs protected data (PROT P) before login. No login was sent."];
    NSInteger status = [self command:[@"USER " stringByAppendingString:login[@"Username"]]];
    if (status == 331) status = [self command:[@"PASS " stringByAppendingString:login[@"Password"]]];
    if (status != 230) return [self fail:@"permission" message:@"The FTPS server refused the login."];
    NSString *action = input[@"action"];
    if ([action isEqual:@"rename"]) {
      if ([self command:[@"RNFR " stringByAppendingString:path]] != 350 ||
          [self command:[NSString stringWithFormat:@"RNTO %@/%@",root,input[@"target"]]] != 250)
        return [self fail:@"conflict" message:@"The FTPS server refused the rename."];
    } else if ([action isEqual:@"delete"] || [action isEqual:@"mkdir"]) {
      NSString *verb = [action isEqual:@"delete"] ? @"DELE " : @"MKD ";
      if ([self command:[verb stringByAppendingString:path]] / 100 != 2)
        return [self fail:@"conflict" message:@"The FTPS server refused the file change."];
    } else return [self transfer:path login:login];
    return @{@"changed":@YES};
  } @finally {
    [_session invalidateAndCancel];
  }
}
@end

static NSDictionary *FTP(NSDictionary *input, ShatterError error) {
  NSDictionary *spec = input[@"spec"];
  NSString *kind = spec[@"Storage"], *host = spec[@"Host"], *root = spec[@"Endpoint"], *action = input[@"action"];
  NSString *key = input[@"key"], *file = input[@"file"], *target = input[@"target"];
  BOOL plain = [kind isEqual:@"ftp"];
  if (!FTPKind(kind) || (plain && spec[@"AllowInsecure"] != (__bridge id)kCFBooleanTrue)) return ShatterFail(error, @"refused", @"FTP is not private. Check the profile.");
  NSDictionary *values = ShatterReadStore(FTPScope(spec), spec[@"Credential"], error);
  if (!values) return nil;
  if ([root hasSuffix:@"/"]) root = [root substringToIndex:root.length-1];
  NSString *path = [root stringByAppendingFormat:@"/%@", key];
  if (!Plain(path) || [path.pathComponents containsObject:@".."] || [path.pathComponents containsObject:@"."]) {
    return ShatterFail(error, @"usage", @"Check the FTP path.");
  }
  BOOL upload = [action isEqual:@"put"], list = [action isEqual:@"list"];
  BOOL rename = [action isEqual:@"rename"] && [spec[@"NoOverwrite"] isEqual:@YES] && Plain(target) && ![target.pathComponents containsObject:@".."];
  if (!list && !upload && !rename && ![action isEqual:@"get"] && ![action isEqual:@"mkdir"] && ![action isEqual:@"delete"])
    return ShatterFail(error, @"refused", @"FTP rename needs a server that refuses replacement.");
  if (upload) {
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if (!file.isAbsolutePath || ![attrs.fileType isEqual:NSFileTypeRegular] || attrs.fileSize > 128*1024*1024)
      return ShatterFail(error, @"refused", @"Choose a regular file up to 128 MB.");
  }
  if (!plain) return [[ShatterFTPS new] run:input path:path root:root login:values];
  NSString *base = [NSString stringWithFormat:@"ftp://%@:%@/", host, spec[@"Port"]];
  NSMutableArray *args = [@[@"-q", @"--silent", @"--config", @"-", @"--proxy", @"", @"--globoff", @"--ftp-skip-pasv-ip",
    @"--max-time", [input[@"timeout"] stringValue], @"--max-filesize", list ? @"4194304" : @"134217728"] mutableCopy];
  if (list) {
    if (![path hasSuffix:@"/"]) path = [path stringByAppendingString:@"/"];
    [args addObjectsFromArray:@[@"--request", @"MLSD"]];
  } else if (upload) {
    [args addObjectsFromArray:@[@"--ftp-create-dirs", @"--upload-file", file]];
  } else if (![action isEqual:@"get"]) {
    [args addObject:@"--head"];
    if (rename) {
      [args addObjectsFromArray:@[@"--quote", [@"RNFR " stringByAppendingString:path], @"--quote", [NSString stringWithFormat:@"RNTO %@/%@", root, target]]];
    } else {
      NSString *verb = [action isEqual:@"mkdir"] ? @"MKD " : @"DELE ";
      [args addObjectsFromArray:@[@"--quote", [verb stringByAppendingString:path]]];
    }
    path = @"/";
  }
  [args addObjectsFromArray:@[@"--url", [base stringByAppendingString:EncodePath(path)]]];
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/curl"];
  task.arguments = args;
  task.environment = @{};
  NSPipe *config = NSPipe.pipe, *output = NSPipe.pipe;
  task.standardInput = config;
  task.standardOutput = output;
  task.standardError = NSFileHandle.fileHandleWithNullDevice;
  NSString *login = [NSString stringWithFormat:@"%@:%@", values[@"Username"], values[@"Password"]];
  NSData *data = Bytes([NSString stringWithFormat:@"user = \"%@\"\n", [login stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""]]);
  if (![task launchAndReturnError:nil]) return ShatterFail(error, @"failed", @"Could not start system curl.");
  BOOL wrote = [config.fileHandleForWriting writeData:data error:nil];
  [config.fileHandleForWriting closeFile];
  __block NSData *reply = nil;
  dispatch_semaphore_t ended = dispatch_semaphore_create(0);
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    reply = [output.fileHandleForReading readDataToEndOfFileAndReturnError:nil];
    dispatch_semaphore_signal(ended);
  });
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + [input[@"timeout"] doubleValue] + 2;
  BOOL stopped = NO, late = NO;
  while (dispatch_semaphore_wait(ended, dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC))) {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (stopped || late) {
      if (now >= until) break;
      continue;
    }
    stopped = ShatterTransferCancelled(input[@"transfer"]) || ShatterFilmClientGone(input);
    late = now >= until;
    if (stopped || late) {
      kill(task.processIdentifier, SIGKILL);
      until = now + 2;
    }
  }
  [task waitUntilExit];
  if (stopped) {
    NSString *why = @"The FTP request was canceled.";
    return upload ? @{@"code":@"refused", @"error":why, @"unconfirmed":@YES} : ShatterFail(error, @"refused", why);
  }
  int status = late ? 28 : task.terminationStatus;
  if (!wrote || status != 0) {
    if (status == 67) return ShatterFail(error, @"permission", @"The FTP server refused the login.");
    if (status == 78) return ShatterFail(error, @"not-found", @"The FTP file was not found.");
    if (status == 63) return ShatterFail(error, @"refused", @"The FTP result is too large.");
    if (status == 21) return ShatterFail(error, @"conflict", @"The FTP server refused the file change.");
    NSString *code = status == 28 ? @"timeout" : @"failed";
    if (upload && wrote && status != 6 && status != 7) return @{@"code":code, @"error":@"Check the FTP server before retrying.", @"unconfirmed":@YES};
    return ShatterFail(error, code, @"Check the FTP connection, folder and server permissions.");
  }
  if (list) return FTPListing(reply, values);
  if ([action isEqual:@"get"] && ![reply writeToFile:file options:NSDataWritingWithoutOverwriting error:nil]) {
    return ShatterFail(error, @"failed", @"Could not stage the FTP file.");
  }
  return @{@"changed":@YES};
}

NSDictionary *ShatterStoreProfile(NSDictionary *source, NSDictionary *input, ShatterError error) {
  NSString *kind = source[@"Storage"];
  BOOL sftp = [kind isEqual:@"sftp"];
  BOOL http = [kind isEqual:@"s3"] || [kind isEqual:@"webdav"];
  if (!sftp && !FTPKind(kind) && !http && ![kind isEqual:@"folder"]) return ShatterFail(error, @"usage", @"Choose folder, sftp, ftp, ftps, s3 or webdav storage.");
  NSMutableSet *allowed = [NSMutableSet setWithArray:@[@"Storage", @"Endpoint", @"Folder", @"Link"]];
  if (FTPKind(kind)) [allowed addObjectsFromArray:@[@"Host", @"Port", @"Username", @"Password", @"AllowInsecure", @"NoOverwrite", @"TLSMode"]];
  if (sftp) [allowed addObjectsFromArray:@[@"Host", @"Port"]];
  if (http) [allowed addObject:@"ContentType"];
  if ([kind isEqual:@"webdav"]) [allowed addObject:@"Authorization"];
  if ([kind isEqual:@"s3"]) [allowed addObjectsFromArray:@[@"Region", @"Expires", @"RenameBucket", @"AccessKey", @"SecretKey"]];
  for (NSString *field in source) {
    if (![allowed containsObject:field]) return ShatterFail(error, @"usage", @"Unknown storage field. Check the profile format in shatter skill.");
  }
  NSMutableDictionary *profile = [NSMutableDictionary dictionary];
  for (NSString *key in @[@"Storage", @"Endpoint", @"Folder", @"Link", @"Host"]) {
    if (!source[key]) continue;
    if (!Plain(source[key])) return ShatterFail(error, @"usage", @"Use plain storage settings without control characters or Keychain references.");
    profile[key] = source[key];
  }
  profile[@"StoreID"] = NSUUID.UUID.UUIDString;
  if (profile[@"Link"] && !Link(profile[@"Link"])) return ShatterFail(error, @"usage", @"Use an HTTPS Link with {key} in its path and no credentials or query.");
  if (http) {
    if (!PublicPath(profile[@"Folder"])) return ShatterFail(error, @"refused", @"Remove credentials from the storage folder.");
    return HTTPProfile(profile, source, input, error);
  }
  NSString *base = profile[@"Endpoint"];
  if (![base hasPrefix:@"/"] || [base.pathComponents containsObject:@".."] || [base.pathComponents containsObject:@"."]) {
    return ShatterFail(error, @"usage", @"Give an absolute destination folder in Endpoint.");
  }
  if (FTPKind(kind)) return FTPProfile(profile, source, input, error);
  if (sftp) {
    NSString *host = profile[@"Host"];
    NSString *pattern = @"^([A-Za-z0-9_][A-Za-z0-9_.-]*@)?[A-Za-z0-9][A-Za-z0-9_.-]*$";
    NSNumber *port = source[@"Port"] ?: @22;
    if (!host.length || host.length > 253 || [host rangeOfString:pattern options:NSRegularExpressionSearch].location == NSNotFound ||
        ![port isKindOfClass:NSNumber.class] || port.integerValue < 1 || port.integerValue > 65535 || port.doubleValue != port.integerValue) {
      return ShatterFail(error, @"usage", @"Give an SFTP Host such as user@server and a valid Port.");
    }
    profile[@"Port"] = port;
  }
  return @{@"spec":profile};
}

@interface ShatterRemoteRead : NSObject <NSURLSessionDataDelegate>
@property(nonatomic) NSMutableData *data;
@property(nonatomic) NSUInteger limit;
@property(nonatomic) dispatch_semaphore_t done;
@property(nonatomic) NSError *failure;
@end

@implementation ShatterRemoteRead
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))complete {
  complete(nil);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
  if (self.data.length + data.length > self.limit) {
    self.failure = ShatterRefusal(@"refused", @"Choose a smaller remote folder or file.");
    [task cancel];
  } else [self.data appendData:data];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)failure {
  if (!self.failure && failure) self.failure = ShatterRefusal(failure.code == NSURLErrorTimedOut ? @"timeout" : @"failed", @"The storage request did not finish.");
  dispatch_semaphore_signal(self.done);
}
@end

static NSData *RemoteRead(NSURLRequest *request, NSUInteger limit, NSDictionary *input, ShatterError error) {
  NSTimeInterval seconds = [input[@"timeout"] doubleValue];
  NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  config.HTTPCookieStorage = nil;
  config.URLCredentialStorage = nil;
  config.URLCache = nil;
  config.timeoutIntervalForResource = seconds;
  ShatterRemoteRead *read = [ShatterRemoteRead new];
  read.data = NSMutableData.data;
  read.limit = limit;
  read.done = dispatch_semaphore_create(0);
  NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:read delegateQueue:nil];
  NSURLSessionDataTask *task = [session dataTaskWithRequest:request];
  [task resume];
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + seconds;
  while (dispatch_semaphore_wait(read.done, dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC))) {
    BOOL stopped = ShatterFilmClientGone(input);
    if (!stopped && NSProcessInfo.processInfo.systemUptime < until) continue;
    [session invalidateAndCancel];
    return ShatterFail(error, stopped ? @"refused" : @"timeout", stopped ? @"The storage request was canceled." : @"The server took too long to answer.");
  }
  [session finishTasksAndInvalidate];
  if (read.failure) {
    *error = read.failure;
    return nil;
  }
  NSInteger status = [(NSHTTPURLResponse *)task.response statusCode];
  if (status == 200 || status == 201 || status == 204 || (status == 207 && [request.HTTPMethod isEqual:@"PROPFIND"])) return read.data;
  NSString *code = status == 403 || status == 401 ? @"permission" : status == 404 ? @"not-found" :
    status == 412 || status == 409 || status == 405 ? @"conflict" : @"failed";
  return ShatterFail(error, code, [NSString stringWithFormat:@"Storage returned HTTP %ld.", (long)status]);
}

static NSXMLNode *Child(NSXMLNode *parent, NSString *name) {
  for (NSXMLNode *node in parent.children) if ([node.localName isEqual:name]) return node;
  return nil;
}

static NSDictionary *RemoteXML(NSData *data, NSURL *url, NSString *prefix, BOOL s3, NSDictionary *values, ShatterError error) {
  NSString *xml = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  if (!xml || [xml containsString:@"<!DOCTYPE"] || [xml containsString:@"<!ENTITY"] || [xml containsString:@"\0"]) {
    return ShatterFail(error, @"refused", @"Choose a UTF-8 listing without document declarations.");
  }
  NSXMLDocument *doc = [[NSXMLDocument alloc] initWithXMLString:xml options:NSXMLNodeLoadExternalEntitiesNever error:nil];
  NSXMLNode *root = doc.rootElement;
  if (![root.localName isEqual:s3 ? @"ListBucketResult" : @"multistatus"]) return ShatterFail(error, @"failed", @"Cannot read the remote listing.");
  NSMutableArray *items = NSMutableArray.array;
  for (NSXMLNode *node in root.children) {
    NSString *name = nil, *size = nil;
    BOOL folder = NO;
    if (s3) {
      folder = [node.localName isEqual:@"CommonPrefixes"];
      if (!folder && ![node.localName isEqual:@"Contents"]) continue;
      NSString *path = Child(node, folder ? @"Prefix" : @"Key").stringValue;
      if (!path || (prefix.length && ![path hasPrefix:prefix])) continue;
      name = [path substringFromIndex:prefix.length];
      size = Child(node, @"Size").stringValue;
    } else {
      if (![node.localName isEqual:@"response"]) continue;
      NSString *href = Child(node, @"href").stringValue;
      if (!href.length) continue;
      NSURL *entry = [NSURL URLWithString:href relativeToURL:url].absoluteURL;
      if (!entry || ![ShatterOrigin(entry) isEqual:ShatterOrigin(url)] || entry.query || entry.fragment) continue;
      NSURLComponents *parts = [NSURLComponents componentsWithURL:entry resolvingAgainstBaseURL:NO];
      NSString *path = parts.path;
      if (![path hasPrefix:prefix] || [parts.percentEncodedPath.lowercaseString containsString:@"%2f"]) continue;
      name = [path substringFromIndex:prefix.length];
      NSXMLNode *prop = nil;
      for (NSXMLNode *status in node.children) {
        if (![status.localName isEqual:@"propstat"] || ![Child(status, @"status").stringValue containsString:@" 200 "]) continue;
        prop = Child(status, @"prop");
        if (prop) break;
      }
      if (!prop) continue;
      folder = Child(Child(prop, @"resourcetype"), @"collection") != nil || [name hasSuffix:@"/"];
      size = Child(prop, @"getcontentlength").stringValue;
    }
    if (folder && [name hasSuffix:@"/"]) name = [name substringToIndex:name.length-1];
    if (!Plain(name) || !name.length || [name containsString:@"/"]) continue;
    for (NSString *value in values.allValues) {
      NSString *tail = [value componentsSeparatedByString:@" "].lastObject;
      if (value.length && ([name containsString:value] || [name containsString:ShatterEncode(value)] ||
          (tail.length && ([name containsString:tail] || [name containsString:ShatterEncode(tail)])))) {
        return ShatterFail(error, @"refused", @"The server echoed a credential in the listing.");
      }
    }
    [items addObject:@{@"name":name, @"folder":@(folder), @"bytes":@(MAX(0, size.longLongValue))}];
  }
  NSString *token = @"";
  if (s3 && [Child(root, @"IsTruncated").stringValue boolValue]) {
    token = Child(root, @"NextContinuationToken").stringValue;
    if (!token.length || token.length > 8192) return ShatterFail(error, @"failed", @"Missing S3 continuation token.");
  }
  return @{@"items":items, @"token":token};
}

static NSDictionary *RemoteHTTP(NSDictionary *input, ShatterError error) {
  NSDictionary *spec = input[@"spec"];
  NSString *key = input[@"key"], *action = input[@"action"], *target = input[@"target"];
  BOOL s3 = [spec[@"Storage"] isEqual:@"s3"], list = [action isEqual:@"list"], get = [action isEqual:@"get"];
  NSString *base = spec[@"Endpoint"];
  NSDictionary *values = nil;
  if (s3 || spec[@"Credential"]) {
    values = ShatterReadStore(Scope(spec), spec[@"Credential"], error);
    if (!values) return nil;
  }
  NSString *prefix = key.length ? [key stringByAppendingString:@"/"] : @"";
  NSString *path = [base stringByAppendingFormat:@"/%@", EncodePath(key)];
  if (list) {
    if (s3) {
      NSString *token = input[@"token"];
      NSString *page = token.length ? [NSString stringWithFormat:@"continuation-token=%@&", ShatterEncode(token)] : @"";
      path = [base stringByAppendingFormat:@"?%@delimiter=%%2F&list-type=2&prefix=%@", page, ShatterEncode(prefix)];
    } else {
      path = [base stringByAppendingFormat:@"/%@", EncodePath(prefix)];
      prefix = [NSURLComponents componentsWithString:path].path;
    }
  } else if ([action isEqual:@"mkdir"]) {
    path = [path stringByAppendingString:@"/"];
  } else if ([action isEqual:@"rename"] && s3) {
    if (![spec[@"RenameBucket"] length]) return ShatterFail(error, @"refused", @"Rename needs S3 RenameObject support. Shatter will not copy and delete the source.");
    path = [base stringByAppendingFormat:@"/%@?renameObject=", EncodePath(target)];
  }
  NSURL *url = [NSURL URLWithString:path encodingInvalidCharacters:NO];
  if (!ShatterOrigin(url) || ![ShatterOrigin(url) isEqual:ShatterOrigin([NSURL URLWithString:base])]) {
    return ShatterFail(error, @"permission", @"Check the storage endpoint.");
  }
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
  if (list && !s3) {
    request.HTTPMethod = @"PROPFIND";
    [request setValue:@"1" forHTTPHeaderField:@"Depth"];
  } else if ([action isEqual:@"mkdir"] || [action isEqual:@"rename"]) {
    if (s3) {
      request.HTTPMethod = @"PUT";
      [request setValue:@"*" forHTTPHeaderField:@"If-None-Match"];
      if ([action isEqual:@"rename"]) {
        NSString *source = [NSString stringWithFormat:@"/%@/%@", spec[@"RenameBucket"], EncodePath(key)];
        [request setValue:source forHTTPHeaderField:@"x-amz-rename-source"];
      }
    } else if ([action isEqual:@"rename"]) {
      request.HTTPMethod = @"MOVE";
      [request setValue:[base stringByAppendingFormat:@"/%@", EncodePath(target)] forHTTPHeaderField:@"Destination"];
      [request setValue:@"F" forHTTPHeaderField:@"Overwrite"];
    } else request.HTTPMethod = @"MKCOL";
  } else if (!get && !list) return ShatterFail(error, @"usage", @"Unknown remote action.");
  if (s3) Sign(request, NSData.data, spec, values, Timestamp());
  else if (values) [request setValue:values[@"Authorization"] forHTTPHeaderField:@"Authorization"];
  NSData *body = RemoteRead(request, get ? 128*1024*1024 : 4*1024*1024, input, error);
  if (!body) return nil;
  if (list) return RemoteXML(body, url, prefix, s3, values, error);
  if (get && ![body writeToFile:input[@"file"] options:NSDataWritingWithoutOverwriting error:nil]) {
    return ShatterFail(error, @"failed", @"Could not stage the download.");
  }
  return @{@"changed":@YES};
}

void ShatterOpenStore(void) {
  ShatterRegister(@"store.picture", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSURL *url = [NSURL fileURLWithPath:input[@"file"]];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (source && CGImageSourceGetType(source)) {
      BOOL fits = ShatterPictureFits(source, error);
      CFRelease(source);
      return fits ? @{@"picture":@YES} : nil;
    }
    if (source) CFRelease(source);
    for (NSString *field in @[@"key", @"out"]) {
      NSString *ext = [input[field] pathExtension];
      if (ext.length && [[UTType typeWithFilenameExtension:ext] conformsToType:UTTypeImage]) {
        return ShatterFail(error, @"refused", @"The remote file is not a readable picture.");
      }
    }
    return @{@"picture":@NO};
  });
  ShatterRegister(@"secret.store-remote", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @try { return RemoteHTTP(input, error); }
    @catch (NSException *exception) { return ShatterFail(error, @"failed", @"Could not complete the remote request."); }
  });
  ShatterRegister(@"secret.store-ftp", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @try { return FTP(input, error); }
    @catch (NSException *exception) { return ShatterFail(error, @"failed", @"Could not complete the FTP request."); }
  });
  ShatterRegister(@"secret.store-http", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @try { return HTTPStore(input, error); }
    @catch (NSException *exception) { return ShatterFail(error, @"failed", @"Could not prepare the storage request."); }
  });
  ShatterRegister(@"secret.store-trash", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *path = input[@"path"];
    if (!Plain(path) || !path.isAbsolutePath || ![NSFileManager.defaultManager trashItemAtURL:[NSURL fileURLWithPath:path] resultingItemURL:nil error:nil]) {
      return ShatterFail(error, @"failed", @"Shatter could not move the shared file to Trash.");
    }
    return @{@"changed":@YES};
  });
}
