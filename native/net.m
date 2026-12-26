#import "bridge.h"
#import <Security/Security.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const NSUInteger MaxReply = 2 * 1024 * 1024;
static const NSUInteger MaxUpload = 128 * 1024 * 1024;
static NSString * const SecretPrefix = @"{shatter-keychain:";
static NSString * const Base64Prefix = @"{shatter-base64:";

static NSDictionary *Reject(NSError **error, NSString *code, NSString *message) {
  if (error) *error = ShatterRefusal(code, message);
  return nil;
}

static NSString *String(id value) {
  return [value isKindOfClass:NSString.class] ? value : nil;
}

static BOOL Account(NSString *value) {
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"];
  return value.length > 0 && value.length <= 120 &&
    [value rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound;
}

static NSMutableDictionary *SecretQuery(NSString *account) {
  return [@{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
    (__bridge id)kSecAttrService: @"si.wlkr.shatter",
    (__bridge id)kSecAttrAccount: account,
    (__bridge id)kSecUseDataProtectionKeychain: @NO} mutableCopy];
}

static NSLock *SecretLock(void) {
  static NSLock *lock;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ lock = [NSLock new]; });
  return lock;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static OSStatus WithKeychain(OSStatus (^work)(void)) {
  NSLock *lock = SecretLock();
  [lock lock];
  Boolean wasAllowed = false;
  OSStatus status = SecKeychainGetUserInteractionAllowed(&wasAllowed);
  if (status == errSecSuccess) {
    status = SecKeychainSetUserInteractionAllowed(false);
    if (status == errSecSuccess) {
      status = work();
      SecKeychainSetUserInteractionAllowed(wasAllowed);
    }
  }
  [lock unlock];
  return status;
}
#pragma clang diagnostic pop

static NSData *ReadSecret(NSString *account, OSStatus *result) {
  NSMutableDictionary *query = SecretQuery(account);
  query[(__bridge id)kSecReturnData] = @YES;
  __block CFTypeRef data = NULL;
  *result = WithKeychain(^OSStatus{
    return SecItemCopyMatching((__bridge CFDictionaryRef)query, &data);
  });
  return CFBridgingRelease(data);
}

static OSStatus AddSecret(NSString *account, NSData *value) {
  NSMutableDictionary *query = SecretQuery(account);
  query[(__bridge id)kSecValueData] = value;
  return WithKeychain(^OSStatus{ return SecItemAdd((__bridge CFDictionaryRef)query, NULL); });
}

static OSStatus RemoveSecret(NSString *account) {
  NSDictionary *query = SecretQuery(account);
  return WithKeychain(^OSStatus{ return SecItemDelete((__bridge CFDictionaryRef)query); });
}

static NSDictionary *SecretOp(NSDictionary *input, NSError **error, NSString *mode) {
  NSString *name = String(input[@"name"]);
  if (!Account(name)) return Reject(error, @"usage", @"Give a valid Keychain item name.");
  if ([mode isEqual:@"has"]) {
    OSStatus status;
    ReadSecret(name, &status);
    if (status == errSecSuccess || status == errSecItemNotFound) return @{@"has": (status == errSecSuccess ? @YES : @NO)};
    return Reject(error, @"permission", @"Shatter could not read the Keychain without interaction.");
  }
  if ([mode isEqual:@"remove"]) {
    OSStatus status = RemoveSecret(name);
    if (status == errSecSuccess || status == errSecItemNotFound) return @{@"changed": (status == errSecSuccess ? @YES : @NO)};
    return Reject(error, @"permission", @"Shatter could not remove the Keychain item without interaction.");
  }
  NSString *path = String(input[@"path"]);
  if (!path.isAbsolutePath) return Reject(error, @"usage", @"Give the absolute path of a secret file.");
  NSData *value = [NSData dataWithContentsOfFile:path options:NSDataReadingUncached error:nil];
  if (!value.length || value.length > 65536) return Reject(error, @"usage", @"Give a nonempty secret file no larger than 64 KB.");
  NSMutableDictionary *query = SecretQuery(name);
  NSDictionary *change = @{(__bridge id)kSecValueData: value};
  OSStatus status = AddSecret(name, value);
  if (status == errSecDuplicateItem) {
    status = WithKeychain(^OSStatus{
      return SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)change);
    });
  }
  if (status == errSecSuccess) return @{@"changed": @YES};
  return Reject(error, @"permission", @"Shatter could not save the Keychain item without interaction.");
}

static NSString *Seal(NSString *literal, NSMutableArray *created, BOOL dry, NSError **error) {
  if (!literal.length) return @"";
  NSString *account = [@"sxcu-" stringByAppendingString:NSUUID.UUID.UUIDString];
  if (!dry && AddSecret(account, [literal dataUsingEncoding:NSUTF8StringEncoding]) != errSecSuccess) {
    Reject(error, @"permission", @"Shatter could not protect the uploader credentials in Keychain.");
    return nil;
  }
  [created addObject:account];
  return [NSString stringWithFormat:@"%@%@}", SecretPrefix, account];
}

static BOOL SyntaxEscape(unichar ch) {
  return ch == '{' || ch == '}' || ch == '\\' || ch == '|' || ch == '$';
}

static NSString *SealTemplate(NSString *value, NSUInteger *position, unichar stop, BOOL dry,
                              NSMutableArray *created, NSUInteger depth, NSError **error) {
  if (depth > 24) {
    Reject(error, @"usage", @"The uploader template is nested too deeply.");
    return nil;
  }
  static NSSet *plain;
  static NSSet *calls;
  static NSSet *dates;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    plain = [NSSet setWithArray:@[@"input", @"filename", @"inputbox", @"prompt"]];
    calls = [NSSet setWithArray:@[@"base64", @"random", @"select", @"inputbox", @"prompt"]];
    dates = [NSSet setWithArray:@[@"%y", @"%mo", @"%d", @"%h", @"%mi", @"%s"]];
  });
  NSMutableString *literal = [NSMutableString string];
  NSMutableString *result = [NSMutableString string];
  while (*position < value.length) {
    NSUInteger at = *position;
    unichar ch = [value characterAtIndex:at];
    if (stop && (ch == stop || ch == '|')) break;
    if (ch == '\\' && at + 1 < value.length && SyntaxEscape([value characterAtIndex:at + 1])) {
      [literal appendString:[value substringWithRange:NSMakeRange(at + 1, 1)]];
      *position += 2;
      continue;
    }
    unichar end = ch == '{' ? '}' : '$';
    NSUInteger next = at + 1;
    NSString *syntax = nil;
    if (ch == '{' || ch == '$') {
      while (next < value.length && next - at <= 12 &&
             [value characterAtIndex:next] >= 'a' && [value characterAtIndex:next] <= 'z') next++;
      if (next < value.length && next > at + 1) {
        NSString *name = [value substringWithRange:NSMakeRange(at + 1, next - at - 1)];
        unichar delimiter = [value characterAtIndex:next];
        if (delimiter == end && [plain containsObject:name]) {
          syntax = [value substringWithRange:NSMakeRange(at, next - at + 1)];
          next++;
        } else if (delimiter == ':' && [calls containsObject:name]) {
          NSMutableString *call = [NSMutableString stringWithString:[value substringWithRange:NSMakeRange(at, next - at + 1)]];
          next++;
          while (next < value.length) {
            NSString *arg = SealTemplate(value, &next, end, dry, created, depth + 1, error);
            if (!arg) return nil;
            [call appendString:arg];
            if (next == value.length) break;
            unichar separator = [value characterAtIndex:next++];
            [call appendFormat:@"%C", separator];
            if (separator == end) { syntax = call; break; }
          }
          if (!syntax) {
            Reject(error, @"usage", @"An uploader template expression is unclosed.");
            return nil;
          }
        }
      }
    } else if (ch == '%') {
      for (NSUInteger width = 3; width >= 2; width--) {
        if (at + width > value.length) continue;
        NSString *token = [value substringWithRange:NSMakeRange(at, width)];
        if ([dates containsObject:token]) { syntax = token; next = at + width; break; }
      }
    }
    if (!syntax) {
      [literal appendFormat:@"%C", ch];
      (*position)++;
      continue;
    }
    NSString *ref = Seal(literal, created, dry, error);
    if (!ref) return nil;
    [result appendString:ref];
    [literal setString:@""];
    [result appendString:syntax];
    *position = next;
  }
  NSString *ref = Seal(literal, created, dry, error);
  if (!ref) return nil;
  [result appendString:ref];
  return result;
}

static NSDictionary *ImportUploader(NSDictionary *input, NSError **error) {
  NSString *path = String(input[@"path"]);
  if (!path.isAbsolutePath) return Reject(error, @"usage", @"Give an absolute uploader file path.");
  NSDictionary *info = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
  if (!info) return Reject(error, @"not-found", @"The uploader file could not be opened.");
  if (![info.fileType isEqual:NSFileTypeRegular] || info.fileSize > 256 * 1024) {
    return Reject(error, @"usage", @"The uploader must be a regular JSON file no larger than 256 KB.");
  }
  NSData *bytes = [NSData dataWithContentsOfFile:path options:NSDataReadingUncached error:nil];
  id source = bytes ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
  if (![source isKindOfClass:NSDictionary.class]) return Reject(error, @"usage", @"The uploader file must contain one JSON object.");
  BOOL dry = [input[@"dry"] isEqual:@YES];
  NSMutableArray *created = [NSMutableArray array];
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  BOOL success = NO;
  @try {
    for (NSString *key in @[@"Version", @"Name", @"DestinationType", @"RequestMethod", @"RequestURL",
           @"Body", @"FileFormName", @"URL", @"ThumbnailURL", @"DeletionURL", @"ErrorMessage", @"RegexList"]) {
      id value = source[key];
      if (!value || value == NSNull.null) continue;
      if (![value isKindOfClass:[key isEqual:@"RegexList"] ? NSArray.class : NSString.class]) {
        return Reject(error, @"usage", @"An uploader setting has the wrong type.");
      }
      if ([value isKindOfClass:NSString.class] &&
          ([value containsString:SecretPrefix] || [value containsString:Base64Prefix])) {
        return Reject(error, @"usage", @"Import an original SXCU file. Shatter Keychain references are local.");
      }
      if ([key isEqual:@"RequestURL"]) {
        NSRange query = [value rangeOfString:@"?"];
        NSUInteger prefix = query.location == NSNotFound ? [value length] : query.location;
        NSString *endpoint = [value substringToIndex:prefix];
        NSRange scheme = [endpoint rangeOfString:@"://"];
        if (scheme.location == NSNotFound) return Reject(error, @"usage", @"The uploader needs an absolute request URL.");
        NSString *authority = [[endpoint substringFromIndex:NSMaxRange(scheme)] componentsSeparatedByString:@"/"].firstObject;
        if ([authority containsString:@"@"]) return Reject(error, @"usage", @"Put credentials in request headers or parameters.");
        if (query.location != NSNotFound) {
          NSUInteger at = NSMaxRange(query);
          NSString *ref = SealTemplate(value, &at, 0, dry, created, 0, error);
          if (!ref) return nil;
          result[key] = [NSString stringWithFormat:@"%@?%@", endpoint, ref];
          continue;
        }
      }
      result[key] = value;
    }
    for (NSString *key in @[@"Parameters", @"Headers", @"Arguments"]) {
      id values = source[key];
      if (!values || values == NSNull.null) continue;
      if (![values isKindOfClass:NSDictionary.class] || [values count] > 64) {
        return Reject(error, @"usage", @"Request fields must be objects with at most 64 entries.");
      }
      NSMutableDictionary *sealed = [NSMutableDictionary dictionary];
      for (NSString *name in values) {
        NSString *value = String(values[name]);
        if (!value || value.length > 16384) return Reject(error, @"usage", @"A request field must contain at most 16 KB of text.");
        NSUInteger at = 0;
        NSString *reference = SealTemplate(value, &at, 0, dry, created, 0, error);
        if (!reference) return nil;
        sealed[name] = reference;
      }
      result[key] = sealed;
    }
    id raw = source[@"Data"] ?: source[@"RequestBody"];
    if (raw && raw != NSNull.null) {
      NSString *rawText = String(raw);
      if (!rawText) return Reject(error, @"usage", @"The request body template must be text.");
      NSUInteger at = 0;
      NSString *reference = SealTemplate(rawText, &at, 0, dry, created, 0, error);
      if (!reference) return nil;
      result[@"Data"] = reference;
    }
    success = YES;
    return @{@"spec": result, @"accounts": created};
  } @finally {
    if (!success && !dry) for (NSString *account in created) RemoveSecret(account);
  }
}

static NSString *PercentEncode(NSString *value) {
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
  return [value stringByAddingPercentEncodingWithAllowedCharacters:allowed];
}

static void Remember(NSMutableSet *values, NSString *value) {
  if (![value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return;
  [values addObject:value];
  NSData *jsonData = [NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingFragmentsAllowed error:nil];
  NSString *json = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
  if (json.length > 2) [values addObject:[json substringWithRange:NSMakeRange(1, json.length - 2)]];
  NSString *encoded = PercentEncode(value);
  if (encoded.length) [values addObject:encoded];
  for (NSString *prefix in @[@"Bearer ", @"Basic ", @"Token "]) {
    if ([value.lowercaseString hasPrefix:prefix.lowercaseString]) {
      NSString *part = [value substringFromIndex:prefix.length];
      if (part.length) {
        [values addObject:part];
        NSString *escaped = PercentEncode(part);
        if (escaped.length) [values addObject:escaped];
      }
    }
  }
}

static NSString *ResolveDepth(NSString *value, NSMutableSet *used, NSUInteger depth, NSError **error) {
  if (depth > 24) {
    Reject(error, @"usage", @"The request template is nested too deeply.");
    return nil;
  }
  NSMutableString *out = [NSMutableString string];
  NSUInteger start = 0;
  while (start < value.length) {
    NSRange remaining = NSMakeRange(start, value.length - start);
    NSRange match = [value rangeOfString:SecretPrefix options:0 range:remaining];
    NSRange base64 = [value rangeOfString:Base64Prefix options:0 range:remaining];
    if (base64.location != NSNotFound && base64.location < match.location) {
      [out appendString:[value substringWithRange:NSMakeRange(start, base64.location - start)]];
      NSUInteger first = NSMaxRange(base64);
      NSUInteger at = first;
      NSUInteger nested = 1;
      for (; at < value.length; at++) {
        unichar ch = [value characterAtIndex:at];
        if (ch == '{') nested++;
        if (ch == '}' && --nested == 0) break;
      }
      if (at == value.length) {
        Reject(error, @"usage", @"A Base64 expression is unclosed.");
        return nil;
      }
      NSString *text = ResolveDepth([value substringWithRange:NSMakeRange(first, at - first)], used, depth + 1, error);
      if (!text) return nil;
      NSString *encoded = [[text dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
      Remember(used, encoded);
      [out appendString:encoded];
      start = at + 1;
      continue;
    }
    if (match.location == NSNotFound) {
      [out appendString:[value substringFromIndex:start]];
      break;
    }
    [out appendString:[value substringWithRange:NSMakeRange(start, match.location - start)]];
    NSUInteger keyStart = NSMaxRange(match);
    NSRange end = [value rangeOfString:@"}" options:0 range:NSMakeRange(keyStart, value.length - keyStart)];
    NSString *name = end.location == NSNotFound ? nil : [value substringWithRange:NSMakeRange(keyStart, end.location - keyStart)];
    if (!Account(name)) {
      Reject(error, @"usage", @"A Keychain reference is invalid.");
      return nil;
    }
    OSStatus status;
    NSData *data = ReadSecret(name, &status);
    NSString *secret = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
    if (!secret.length) {
      Reject(error, status == errSecItemNotFound ? @"not-found" : @"permission", @"A required Keychain item is unavailable.");
      return nil;
    }
    Remember(used, secret);
    [out appendString:secret];
    start = NSMaxRange(end);
  }
  return out;
}

static NSString *Resolve(NSString *value, NSMutableSet *used, NSError **error) {
  return ResolveDepth(value, used, 0, error);
}

static NSDictionary *ResolvedFields(id value, NSMutableSet *used, NSError **error) {
  if (!value || value == NSNull.null) return @{};
  if (![value isKindOfClass:NSDictionary.class]) return Reject(error, @"usage", @"Request fields must be an object.");
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in value) {
    NSString *entry = String(value[key]);
    if (!entry) return Reject(error, @"usage", @"Request field values must be text.");
    NSString *resolved = Resolve(entry, used, error);
    if (!resolved) return nil;
    result[key] = resolved;
  }
  return result;
}

static NSString *Redacted(NSString *value, NSSet<NSString *> *used) {
  NSArray *ordered = [used.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
    if (a.length == b.length) return NSOrderedSame;
    return a.length > b.length ? NSOrderedAscending : NSOrderedDescending;
  }];
  NSMutableString *text = [value mutableCopy];
  for (NSString *secret in ordered) {
    [text replaceOccurrencesOfString:secret withString:@"[redacted]" options:NSLiteralSearch range:NSMakeRange(0, text.length)];
  }
  return text;
}

static BOOL AllowedURL(NSURL *url) {
  NSString *scheme = url.scheme.lowercaseString;
  return url.host.length && !url.user && !url.password &&
    ([scheme isEqual:@"https"] || ([scheme isEqual:@"http"] && [url.host isEqual:@"127.0.0.1"]));
}

static BOOL SameOrigin(NSURL *a, NSURL *b) {
  if (![a.scheme.lowercaseString isEqual:b.scheme.lowercaseString] || ![a.host.lowercaseString isEqual:b.host.lowercaseString]) return NO;
  NSInteger defaultPort = [a.scheme.lowercaseString isEqual:@"https"] ? 443 : 80;
  return (a.port ? a.port.integerValue : defaultPort) == (b.port ? b.port.integerValue : defaultPort);
}

static NSString *QuotePart(NSString *value) {
  return [[value stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"]
    stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
}

static void Append(NSMutableData *body, NSString *text) {
  [body appendData:[text dataUsingEncoding:NSUTF8StringEncoding]];
}

static BOOL SafeLine(NSString *text) {
  return [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static NSData *RequestBody(NSDictionary *input, NSDictionary *fields, NSString **contentType, NSMutableSet *used, NSError **error) {
  NSString *kind = String(input[@"body"]) ?: @"None";
  if ([kind isEqual:@"None"]) return NSData.data;
  if ([kind isEqual:@"FormURLEncoded"]) {
    NSMutableArray *pairs = [NSMutableArray array];
    for (NSString *key in fields) {
      [pairs addObject:[NSString stringWithFormat:@"%@=%@", PercentEncode(key), PercentEncode(fields[key])]];
    }
    *contentType = @"application/x-www-form-urlencoded";
    return [[pairs componentsJoinedByString:@"&"] dataUsingEncoding:NSUTF8StringEncoding];
  }
  NSString *file = String(input[@"file"]);
  NSString *text = Resolve(String(input[@"data"]) ?: @"", used, error);
  if (!text) return nil;
  NSData *fileBytes = nil;
  if (file.length) {
    if (!file.isAbsolutePath) {
      Reject(error, @"usage", @"Give an absolute upload file path.");
      return nil;
    }
    NSDictionary *info = [NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if (![info.fileType isEqual:NSFileTypeRegular] || info.fileSize > MaxUpload) {
      Reject(error, @"refused", @"The upload must be a regular file no larger than 128 MB.");
      return nil;
    }
    fileBytes = [NSData dataWithContentsOfFile:file options:NSDataReadingMappedIfSafe error:nil];
    if (!fileBytes || fileBytes.length > MaxUpload) {
      Reject(error, @"failed", @"Shatter could not read the upload file.");
      return nil;
    }
  }
  if ([kind isEqual:@"JSON"] || [kind isEqual:@"XML"]) {
    *contentType = [kind isEqual:@"JSON"] ? @"application/json" : @"application/xml";
    if ([kind isEqual:@"JSON"] && !text.length && fields.count) {
      return [NSJSONSerialization dataWithJSONObject:fields options:0 error:nil];
    }
    return [text dataUsingEncoding:NSUTF8StringEncoding];
  }
  if ([kind isEqual:@"Binary"]) {
    *contentType = @"application/octet-stream";
    return fileBytes ?: [text dataUsingEncoding:NSUTF8StringEncoding];
  }
  if (![kind isEqual:@"MultipartFormData"]) {
    Reject(error, @"usage", @"The upload body type is unknown.");
    return nil;
  }
  NSString *boundary = NSUUID.UUID.UUIDString;
  *contentType = [@"multipart/form-data; boundary=" stringByAppendingString:boundary];
  NSMutableData *body = [NSMutableData data];
  for (NSString *key in fields) {
    if (!SafeLine(key)) {
      Reject(error, @"usage", @"A multipart field name is invalid.");
      return nil;
    }
    Append(body, [NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", boundary, QuotePart(key), fields[key]]);
  }
  if (fileBytes) {
    NSString *name = String(input[@"fileField"]);
    NSString *filename = String(input[@"filename"]) ?: file.lastPathComponent;
    if (!name.length || !filename.length || !SafeLine(name) || !SafeLine(filename)) {
      Reject(error, @"usage", @"Give a valid multipart file field and file name.");
      return nil;
    }
    NSString *mime = [UTType typeWithFilenameExtension:filename.pathExtension].preferredMIMEType ?: @"application/octet-stream";
    Append(body, [NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"; filename=\"%@\"\r\nContent-Type: %@\r\n\r\n", boundary, QuotePart(name), QuotePart(filename), mime]);
    [body appendData:fileBytes];
    Append(body, @"\r\n");
  }
  Append(body, [NSString stringWithFormat:@"--%@--\r\n", boundary]);
  return body;
}

@interface ShatterTransfer : NSObject <NSURLSessionDataDelegate, NSURLSessionTaskDelegate>
@property(nonatomic) NSMutableData *reply;
@property(nonatomic) dispatch_semaphore_t done;
@property(nonatomic) NSURL *origin;
@property(nonatomic) NSString *identifier;
@property(nonatomic) NSError *failure;
@property(nonatomic) BOOL sensitive;
@property(nonatomic) NSInteger redirects;
@property(nonatomic) int64_t lastProgress;
@end

@implementation ShatterTransfer
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
  willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
  completionHandler:(void (^)(NSURLRequest *))complete {
  BOOL allowed = ++self.redirects <= 5 && AllowedURL(request.URL) &&
    (SameOrigin(self.origin, request.URL) ||
     (!self.sensitive && [request.HTTPMethod isEqual:@"GET"] && [request.URL.scheme isEqual:@"https"]));
  complete(allowed ? request : nil);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
  didSendBodyData:(int64_t)bytes totalBytesSent:(int64_t)sent totalBytesExpectedToSend:(int64_t)total {
  if (sent != total && sent - self.lastProgress < 262144) return;
  self.lastProgress = sent;
  ShatterEmit(@"share.progress", @{@"id": self.identifier, @"bytes": @(sent), @"total": @(total)});
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
  if (self.reply.length + data.length > MaxReply) {
    self.failure = ShatterRefusal(@"refused", @"The server reply exceeds 2 MB.");
    [task cancel];
    return;
  }
  [self.reply appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
  if (!self.failure && error) {
    if (error.code == NSURLErrorTimedOut) {
      self.failure = ShatterRefusal(@"timeout", @"The server took too long to answer.");
    } else if (error.code == NSURLErrorCancelled) {
      self.failure = ShatterRefusal(@"refused", @"The upload was canceled.");
    } else {
      self.failure = ShatterRefusal(@"failed", @"Shatter could not complete the HTTP request.");
    }
  }
  dispatch_semaphore_signal(self.done);
}
@end

static NSLock *TransferLock;
static NSMutableDictionary<NSString *, NSURLSessionTask *> *Transfers;

static NSDictionary *Send(NSDictionary *input, NSError **error) {
  NSMutableSet<NSString *> *used = [NSMutableSet set];
  NSString *rawURL = Resolve(String(input[@"url"]) ?: @"", used, error);
  if (!rawURL) return nil;
  NSURLComponents *url = [NSURLComponents componentsWithString:rawURL];
  if (!AllowedURL(url.URL)) return Reject(error, @"usage", @"Give an HTTPS upload URL or a local mock URL.");
  NSDictionary *parameters = ResolvedFields(input[@"parameters"], used, error);
  NSDictionary *headers = parameters ? ResolvedFields(input[@"headers"], used, error) : nil;
  NSDictionary *fields = headers ? ResolvedFields(input[@"fields"], used, error) : nil;
  if (!fields) return nil;
  if (parameters.count) {
    NSMutableArray *query = [NSMutableArray array];
    if (url.percentEncodedQuery.length) [query addObject:url.percentEncodedQuery];
    for (NSString *key in parameters) {
      [query addObject:[NSString stringWithFormat:@"%@=%@", PercentEncode(key), PercentEncode(parameters[key])]];
    }
    url.percentEncodedQuery = [query componentsJoinedByString:@"&"];
  }
  NSString *method = String(input[@"method"]) ?: @"GET";
  if (![@[@"GET", @"POST", @"PUT", @"PATCH", @"DELETE"] containsObject:method]) {
    return Reject(error, @"usage", @"The upload HTTP method is unknown.");
  }
  NSString *contentType = nil;
  NSData *body = RequestBody(input, fields, &contentType, used, error);
  if (!body) return nil;
  if (body.length && [method isEqual:@"GET"]) return Reject(error, @"usage", @"GET uploads require a body-free configuration.");
  if (body.length > MaxUpload) return Reject(error, @"refused", @"The upload body exceeds 128 MB.");
  double seconds = [input[@"timeout"] isKindOfClass:NSNumber.class] ? [input[@"timeout"] doubleValue] : 30;
  if (!isfinite(seconds) || seconds < 1 || seconds > 120) return Reject(error, @"usage", @"Use an upload timeout from 1 to 120 seconds.");
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url.URL];
  request.HTTPMethod = method;
  if (contentType) [request setValue:contentType forHTTPHeaderField:@"Content-Type"];
  NSCharacterSet *headerChars = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$%&'*+-.^`_|~"];
  for (NSString *key in headers) {
    if (!key.length || [key rangeOfCharacterFromSet:headerChars.invertedSet].location != NSNotFound || !SafeLine(headers[key])) {
      return Reject(error, @"usage", @"An HTTP header name or value is invalid.");
    }
    if ([key caseInsensitiveCompare:@"Content-Length"] == NSOrderedSame) {
      if (![headers[key] isEqual:[@(body.length) stringValue]]) return Reject(error, @"usage", @"Content-Length must match the encoded body.");
      continue;
    }
    if ([key caseInsensitiveCompare:@"Transfer-Encoding"] == NSOrderedSame) {
      return Reject(error, @"usage", @"NSURLSession sets Transfer-Encoding.");
    }
    [request setValue:headers[key] forHTTPHeaderField:key];
  }
  NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  configuration.HTTPCookieStorage = nil;
  configuration.HTTPShouldSetCookies = NO;
  configuration.URLCredentialStorage = nil;
  configuration.URLCache = nil;
  configuration.timeoutIntervalForRequest = seconds;
  configuration.timeoutIntervalForResource = seconds;
  ShatterTransfer *transfer = [ShatterTransfer new];
  transfer.reply = [NSMutableData data];
  transfer.done = dispatch_semaphore_create(0);
  transfer.origin = url.URL;
  transfer.identifier = String(input[@"id"]) ?: NSUUID.UUID.UUIDString;
  if (!Account(transfer.identifier)) return Reject(error, @"usage", @"Give a valid transfer identifier.");
  transfer.sensitive = used.count || body.length || headers.count || url.query.length;
  NSURLSession *session = [NSURLSession sessionWithConfiguration:configuration delegate:transfer delegateQueue:nil];
  NSURLSessionTask *task = body.length ? [session uploadTaskWithRequest:request fromData:body] : [session dataTaskWithRequest:request];
  [TransferLock lock];
  BOOL busy = Transfers.count >= 8 || Transfers[transfer.identifier] != nil;
  if (!busy) Transfers[transfer.identifier] = task;
  [TransferLock unlock];
  if (busy) {
    [session invalidateAndCancel];
    return Reject(error, @"busy", @"The transfer is already running or all upload slots are in use.");
  }
  [task resume];
  BOOL expired = dispatch_semaphore_wait(transfer.done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)((seconds + 1) * NSEC_PER_SEC))) != 0;
  [session finishTasksAndInvalidate];
  [TransferLock lock];
  [Transfers removeObjectForKey:transfer.identifier];
  [TransferLock unlock];
  if (expired) {
    [task cancel];
    return Reject(error, @"timeout", @"The server took too long to answer.");
  }
  if (transfer.failure) {
    if (error) *error = transfer.failure;
    return nil;
  }
  NSHTTPURLResponse *response = (NSHTTPURLResponse *)task.response;
  if (![response isKindOfClass:NSHTTPURLResponse.class]) return Reject(error, @"failed", @"The server did not return HTTP.");
  NSString *reply = [[NSString alloc] initWithData:transfer.reply encoding:NSUTF8StringEncoding] ?: @"";
  NSMutableDictionary *responseHeaders = [NSMutableDictionary dictionary];
  [response.allHeaderFields enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
    if ([key isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) {
      NSString *name = [key lowercaseString];
      if (![@[@"set-cookie", @"authorization", @"proxy-authorization"] containsObject:name] &&
          [Redacted(name, used) isEqual:name]) responseHeaders[name] = Redacted(value, used);
    }
  }];
  return @{@"id": transfer.identifier, @"status": @(response.statusCode), @"headers": responseHeaders,
    @"body": Redacted(reply, used), @"url": Redacted(response.URL.absoluteString ?: @"", used)};
}

static NSDictionary *Extract(NSString *mode, NSDictionary *input, NSError **error) {
  NSString *text = String(input[@"text"]) ?: @"";
  NSString *pattern = String(input[@"pattern"]) ?: @"";
  if (text.length > MaxReply || !pattern.length || pattern.length > 8192) {
    return Reject(error, @"usage", @"The response expression is missing or too long.");
  }
  if ([mode isEqual:@"xml"]) {
    NSXMLDocument *doc = [[NSXMLDocument alloc] initWithXMLString:text options:NSXMLNodeLoadExternalEntitiesNever error:nil];
    if (!doc) return @{@"value": @""};
    NSError *invalid = nil;
    NSArray<NSXMLNode *> *nodes = [doc nodesForXPath:pattern error:&invalid];
    if (invalid) return Reject(error, @"usage", @"The response XPath is invalid.");
    return @{@"value": nodes.firstObject.stringValue ?: @""};
  }
  NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
  if (!regex) return Reject(error, @"usage", @"The response regular expression is invalid.");
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.25];
  __block NSTextCheckingResult *found = nil;
  __block BOOL expired = NO;
  [regex enumerateMatchesInString:text options:NSMatchingReportProgress range:NSMakeRange(0, text.length)
    usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
      if (match) { found = match; *stop = YES; }
      else if (deadline.timeIntervalSinceNow <= 0) { expired = YES; *stop = YES; }
    }];
  if (expired) return Reject(error, @"timeout", @"The response regular expression took too long.");
  if (!found) return @{@"value": @""};
  NSString *group = String(input[@"group"]) ?: @"0";
  NSCharacterSet *notDigits = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
  NSRange range;
  if (group.length && [group rangeOfCharacterFromSet:notDigits].location == NSNotFound) {
    NSUInteger index = (NSUInteger)group.longLongValue;
    range = index < found.numberOfRanges ? [found rangeAtIndex:index] : NSMakeRange(NSNotFound, 0);
  } else {
    range = [found rangeWithName:group];
  }
  return @{@"value": range.location == NSNotFound ? @"" : [text substringWithRange:range]};
}

void ShatterOpenNet(void) {
  TransferLock = [NSLock new];
  Transfers = [NSMutableDictionary dictionary];
  ShatterRegister(@"net.send", ^NSDictionary *(NSDictionary *input, NSError **error) {
    @try { return Send(input, error); }
    @catch (NSException *exception) { return Reject(error, @"failed", @"Shatter could not build the HTTP request."); }
  });
  ShatterRegister(@"net.status", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *identifier = String(input[@"id"]);
    if (!Account(identifier)) return Reject(error, @"usage", @"Give a valid transfer identifier.");
    [TransferLock lock];
    NSURLSessionTask *task = Transfers[identifier];
    [TransferLock unlock];
    if (!task) return Reject(error, @"not-found", @"No transfer is running with this ID.");
    return @{@"id": identifier, @"sent": @(task.countOfBytesSent), @"total": @(task.countOfBytesExpectedToSend),
      @"received": @(task.countOfBytesReceived)};
  });
  ShatterRegister(@"net.base64", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *value = String(input[@"text"]) ?: @"";
    return @{@"value": [[value dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0]};
  });
  ShatterRegister(@"net.cancel", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *identifier = String(input[@"id"]);
    if (!Account(identifier)) return Reject(error, @"usage", @"Give a valid transfer identifier.");
    [TransferLock lock];
    NSURLSessionTask *task = Transfers[identifier];
    [TransferLock unlock];
    [task cancel];
    return @{@"changed": (task ? @YES : @NO)};
  });
  ShatterRegister(@"secret.import", ^NSDictionary *(NSDictionary *input, NSError **error) {
    @try { return ImportUploader(input, error); }
    @catch (NSException *exception) { return Reject(error, @"failed", @"Shatter could not read the uploader safely."); }
  });
  for (NSString *mode in @[@"xml", @"regex"]) {
    ShatterRegister([@"net." stringByAppendingString:mode], ^NSDictionary *(NSDictionary *input, NSError **error) {
      @try { return Extract(mode, input, error); }
      @catch (NSException *exception) { return Reject(error, @"usage", @"The response expression is invalid."); }
    });
  }
  for (NSString *mode in @[@"has", @"set", @"remove"]) {
    ShatterRegister([@"secret." stringByAppendingString:mode], ^NSDictionary *(NSDictionary *input, NSError **error) {
      return SecretOp(input, error, mode);
    });
  }
}
