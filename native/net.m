#import "store.h"
#import "support.h"
#import <copyfile.h>
#import <sys/stat.h>
#import <sys/file.h>
#import <fcntl.h>
#import <unistd.h>
#import <Security/Security.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const NSUInteger MaxReply = 2 * 1024 * 1024;
static const NSUInteger MaxUpload = 128 * 1024 * 1024;
static const NSUInteger MaxLink = 8192;
static NSString * const SecretPrefix = @"{shatter-keychain:";
static NSString * const Base64Prefix = @"{shatter-base64:";
static NSString * const LiteralPrefix = @"{shatter-literal:";

static BOOL AllowedURL(NSURL *url);

NSURLSessionConfiguration *ShatterSessionConfiguration(NSTimeInterval seconds) {
  NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  config.HTTPCookieStorage = nil;
  config.URLCredentialStorage = nil;
  config.URLCache = nil;
  config.timeoutIntervalForResource = seconds;
  return config;
}

NSString *ShatterOrigin(NSURL *url) {
  if (!AllowedURL(url)) return nil;
  NSURLComponents *origin = [NSURLComponents new];
  origin.scheme = url.scheme.lowercaseString;
  origin.host = url.host.lowercaseString;
  origin.port = url.port ?: ([origin.scheme isEqual:@"https"] ? @443 : @80);
  return origin.string;
}

static NSString *TemplateOrigin(NSString *text) {
  NSRange scheme = [text rangeOfString:@"://"];
  if (scheme.location == NSNotFound) return nil;
  NSUInteger first = NSMaxRange(scheme);
  NSRange slash = [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]
    options:0 range:NSMakeRange(first, text.length - first)];
  NSUInteger end = slash.location == NSNotFound ? text.length : slash.location;
  NSString *authority = [text substringToIndex:end];
  if ([authority containsString:@"{"] || [authority containsString:@"$"]) return nil;
  return ShatterOrigin([NSURL URLWithString:authority]);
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

static NSData *SecretData(NSString *origin, NSString *value) {
  return [NSJSONSerialization dataWithJSONObject:@{@"origin": origin, @"value": value} options:0 error:nil];
}

static NSDictionary *SecretOp(NSDictionary *input, ShatterError error, NSString *mode) {
  NSString *name = String(input[@"name"]);
  if (!Account(name)) return ShatterFail(error, @"usage", @"Give a valid Keychain item name.");
  if ([mode isEqual:@"has"]) {
    OSStatus status;
    ReadSecret(name, &status);
    if (status == errSecSuccess || status == errSecItemNotFound) return @{@"has": (status == errSecSuccess ? @YES : @NO)};
    return ShatterFail(error, @"permission", @"Shatter could not read the Keychain without interaction.");
  }
  if ([mode isEqual:@"remove"]) {
    OSStatus status = RemoveSecret(name);
    if (status == errSecSuccess || status == errSecItemNotFound) return @{@"changed": (status == errSecSuccess ? @YES : @NO)};
    return ShatterFail(error, @"permission", @"Shatter could not remove the Keychain item without interaction.");
  }
  NSString *path = String(input[@"path"]);
  if (!path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give the absolute path of a secret file.");
  NSData *value = [NSData dataWithContentsOfFile:path options:NSDataReadingUncached error:nil];
  if (!value.length || value.length > 65536) return ShatterFail(error, @"usage", @"Give a nonempty secret file no larger than 64 KB.");
  NSString *origin = TemplateOrigin(String(input[@"origin"]) ?: @"");
  NSString *text = [[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding];
  if (!origin || !text.length) return ShatterFail(error, @"usage", @"Give a valid request origin and a UTF-8 secret file.");
  value = SecretData(origin, text);
  NSMutableDictionary *query = SecretQuery(name);
  NSDictionary *change = @{(__bridge id)kSecValueData: value};
  OSStatus status = AddSecret(name, value);
  if (status == errSecDuplicateItem) {
    status = WithKeychain(^OSStatus{
      return SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)change);
    });
  }
  if (status == errSecSuccess) return @{@"changed": @YES};
  return ShatterFail(error, @"permission", @"Shatter could not save the Keychain item without interaction.");
}

@interface ShatterSeals : NSObject
@property(nonatomic) NSMutableDictionary<NSString *, NSData *> *pending;
@property(nonatomic) NSString *origin;
@property(nonatomic) NSArray *plainInputs;
@end
@implementation ShatterSeals
@end

static NSString *Seal(NSString *literal, ShatterSeals *seals, ShatterError error) {
  if (!literal.length) return @"";
  if (!seals.origin) {
    return ShatterFail(error, @"usage", @"Credentials require a fixed HTTPS request origin or a local mock origin.");
  }
  if (seals.pending.count >= 256) {
    return ShatterFail(error, @"usage", @"The uploader has too many credential values.");
  }
  NSString *account = [@"sxcu-" stringByAppendingString:NSUUID.UUID.UUIDString];
  seals.pending[account] = SecretData(seals.origin, literal);
  return [NSString stringWithFormat:@"%@%@}", SecretPrefix, account];
}

static BOOL SaveSeals(ShatterSeals *seals, NSDictionary *input, ShatterError error) {
  if (!seals.pending.count || [input[@"dry"] isEqual:@YES]) return YES;
  NSString *journal = String(input[@"journal"]);
  if (!journal.isAbsolutePath) {
    ShatterFail(error, @"usage", @"A private import journal is required.");
    return NO;
  }
  NSData *data = [NSJSONSerialization dataWithJSONObject:seals.pending.allKeys options:0 error:nil];
  if (![data writeToFile:journal options:NSDataWritingAtomic error:nil]) {
    ShatterFail(error, @"failed", @"Shatter could not write the private credential journal.");
    return NO;
  }
  for (NSString *account in seals.pending) {
    if (AddSecret(account, seals.pending[account]) != errSecSuccess) {
      ShatterFail(error, @"permission", @"Shatter could not protect the uploader credentials in Keychain.");
      return NO;
    }
  }
  return YES;
}

NSString *ShatterSealStore(NSString *scope, NSDictionary *values, NSDictionary *input, ShatterError error) {
  ShatterSeals *seals = [ShatterSeals new];
  seals.pending = [NSMutableDictionary dictionary];
  seals.origin = scope;
  NSData *data = [NSJSONSerialization dataWithJSONObject:values options:0 error:nil];
  NSString *ref = Seal([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding], seals, error);
  return ref && SaveSeals(seals, input, error) ? ref : nil;
}

static BOOL CredentialKey(NSString *key) {
  NSString *name = [[key.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet]
    componentsJoinedByString:@""];
  for (NSString *hint in @[@"auth", @"key", @"token", @"secret", @"pass", @"pwd", @"credential",
                            @"cookie", @"sig", @"session", @"webhook"]) {
    if ([name containsString:hint]) return YES;
  }
  return [name isEqual:@"pin"];
}

BOOL ShatterCredentialValue(NSString *value) {
  if ([value.lowercaseString hasPrefix:@"bearer "] || [value.lowercaseString hasPrefix:@"basic "] ||
      [value.lowercaseString hasPrefix:@"token "]) return YES;
  if (value.length < 24 || value.length > 512) return NO;
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~+/="];
  if ([value rangeOfCharacterFromSet:allowed.invertedSet].location != NSNotFound) return NO;
  BOOL letter = [value rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location != NSNotFound;
  BOOL number = [value rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet].location != NSNotFound;
  return letter && number;
}

static NSString *EscapeTemplate(NSString *text) {
  NSMutableString *escaped = [NSMutableString string];
  for (NSUInteger i = 0; i < text.length; i++) {
    unichar c = [text characterAtIndex:i];
    if (c == '{' || c == '}' || c == '\\' || c == '$' || c == '|') [escaped appendString:@"\\"];
    [escaped appendFormat:@"%C", c];
  }
  return escaped;
}

static BOOL SyntaxEscape(unichar ch) {
  return ch == '{' || ch == '}' || ch == '\\' || ch == '|' || ch == '$';
}

static NSString *SealTemplate(NSString *value, NSUInteger *position, unichar stop, BOOL protect,
                              ShatterSeals *seals, NSUInteger depth, ShatterError error) {
  if (depth > 24) {
    return ShatterFail(error, @"usage", @"The uploader template is nested too deeply.");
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
             (([value characterAtIndex:next] >= 'a' && [value characterAtIndex:next] <= 'z') ||
              ([value characterAtIndex:next] >= '0' && [value characterAtIndex:next] <= '9'))) next++;
      if (next < value.length && next > at + 1) {
        NSString *name = [value substringWithRange:NSMakeRange(at + 1, next - at - 1)];
        unichar delimiter = [value characterAtIndex:next];
        if (delimiter == end && [plain containsObject:name]) {
          syntax = [value substringWithRange:NSMakeRange(at, next - at + 1)];
          next++;
        } else if (delimiter == ':' && [calls containsObject:name]) {
          NSMutableString *call = [NSMutableString stringWithString:[value substringWithRange:NSMakeRange(at, next - at + 1)]];
          next++;
          BOOL label = [name isEqual:@"inputbox"] || [name isEqual:@"prompt"];
          BOOL guard = protect || [name isEqual:@"base64"];
          while (next < value.length) {
            NSUInteger from = next;
            NSString *arg = SealTemplate(value, &next, end, guard && !label, seals, depth + 1, error);
            if (!arg) return nil;
            if (label) {
              NSString *title = [value substringWithRange:NSMakeRange(from, next - from)];
              if (!title.length || CredentialKey(title) || ![seals.plainInputs containsObject:title]) guard = YES;
            }
            label = NO;
            [call appendString:arg];
            if (next == value.length) break;
            unichar separator = [value characterAtIndex:next++];
            [call appendFormat:@"%C", separator];
            if (separator == end) { syntax = call; break; }
          }
          if (!syntax) {
            return ShatterFail(error, @"usage", @"An uploader template expression is unclosed.");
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
    NSString *ref = (protect ? Seal(literal, seals, error) : EscapeTemplate(literal));
    if (!ref) return nil;
    [result appendString:ref];
    [literal setString:@""];
    [result appendString:syntax];
    *position = next;
  }
  NSString *ref = (protect ? Seal(literal, seals, error) : EscapeTemplate(literal));
  if (!ref) return nil;
  [result appendString:ref];
  return result;
}

static NSRange Separator(NSString *text, NSString *delimiters, NSUInteger start) {
  if (start >= text.length) return NSMakeRange(NSNotFound, 0);
  NSUInteger braces = 0;
  BOOL legacy = NO;
  for (NSUInteger i = start; i < text.length; i++) {
    unichar ch = [text characterAtIndex:i];
    if (ch == '\\' && i + 1 < text.length) { i++; continue; }
    if (ch == '{') { braces++; continue; }
    if (ch == '}' && braces) { braces--; continue; }
    if (!braces && ch == '$') { legacy = !legacy; continue; }
    if (!braces && !legacy && [delimiters rangeOfString:[NSString stringWithFormat:@"%C", ch]].location != NSNotFound) {
      return NSMakeRange(i, 1);
    }
  }
  return NSMakeRange(NSNotFound, 0);
}

static NSString *SealURL(NSString *value, ShatterSeals *seals, ShatterError error) {
  NSRange scheme = [value rangeOfString:@"://"];
  if (scheme.location == NSNotFound ||
      !([value hasPrefix:@"https://"] || [value hasPrefix:@"http://"])) return value;
  NSUInteger authorityStart = NSMaxRange(scheme);
  NSRange firstBreak = Separator(value, @"/?#", authorityStart);
  NSUInteger at = firstBreak.location == NSNotFound ? value.length : firstBreak.location;
  NSString *authority = [value substringWithRange:NSMakeRange(authorityStart, at - authorityStart)];
  if ([authority containsString:@"@"]) {
    return ShatterFail(error, @"usage", @"Put URL credentials in request headers or parameters.");
  }
  NSMutableString *result = [[value substringToIndex:at] mutableCopy];
  BOOL webhook = NO;
  NSUInteger webhookPosition = 0;
  NSString *last = @"";
  while (at < value.length && [value characterAtIndex:at] == '/') {
    NSUInteger start = ++at;
    NSRange next = Separator(value, @"/?#", at);
    at = next.location == NSNotFound ? value.length : next.location;
    NSString *segment = [value substringWithRange:NSMakeRange(start, at - start)];
    BOOL private = ShatterCredentialValue(segment) || CredentialKey(last) || (webhook && webhookPosition++ >= 1);
    NSUInteger position = 0;
    NSString *safe = private || [segment containsString:@"inputbox"] || [segment containsString:@"prompt"]
      ? SealTemplate(segment, &position, 0, private, seals, 0, error) : segment;
    if (!safe) return nil;
    [result appendFormat:@"/%@", safe];
    if ([segment.lowercaseString isEqual:@"webhooks"]) { webhook = YES; webhookPosition = 0; }
    last = [segment.lowercaseString isEqual:@"webhooks"] ? @"" : segment;
  }
  if (at < value.length && [value characterAtIndex:at] == '?') {
    [result appendString:@"?"];
    at++;
    while (at < value.length && [value characterAtIndex:at] != '#') {
      NSUInteger start = at;
      NSRange end = Separator(value, @"&#", start);
      at = end.location == NSNotFound ? value.length : end.location;
      NSString *pair = [value substringWithRange:NSMakeRange(start, at - start)];
      NSRange equal = Separator(pair, @"=", 0);
      if (equal.location == NSNotFound) [result appendString:pair];
      else {
        NSString *name = [pair substringToIndex:equal.location];
        NSString *text = [pair substringFromIndex:NSMaxRange(equal)];
        BOOL protect = CredentialKey(name.stringByRemovingPercentEncoding ?: name) || ShatterCredentialValue(text);
        NSUInteger index = 0;
        NSString *safe = protect || [text containsString:@"inputbox"] || [text containsString:@"prompt"]
          ? SealTemplate(text, &index, 0, protect, seals, 0, error) : text;
        if (!safe) return nil;
        [result appendFormat:@"%@=%@", name, safe];
      }
      if (at < value.length && [value characterAtIndex:at] == '&') {
        [result appendString:@"&"];
        at++;
      }
    }
  }
  if (at < value.length) [result appendString:[value substringFromIndex:at]];
  return result;
}

static NSString *SealBody(NSString *text, ShatterSeals *seals, ShatterError error) {
  NSRegularExpression *fields = [NSRegularExpression regularExpressionWithPattern:
    @"\"([A-Za-z0-9_. -]+)\"\\s*:\\s*(?:\"((?:[^\"\\\\]|\\\\.)*)\"|(-?[0-9][0-9.eE+-]*))"
    @"|>([^<>]*)</([A-Za-z0-9_.:-]+)\\s*>"
    @"|([A-Za-z0-9_.:-]+)\\s*=\\s*(?:\"([^\"<>]*)\"|'([^'<>]*)')"
    @"|(?<![^&?\\s])([A-Za-z0-9_.-]+)=([^&\\s\"'<>{}$\\\\]+)(?=[&\\s]|$)"
    options:0 error:nil];
  NSMutableString *body = [NSMutableString string];
  NSUInteger end = 0;
  for (NSTextCheckingResult *part in [fields matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
    NSRange keyRange = NSMakeRange(NSNotFound, 0), valueRange = keyRange;
    for (NSNumber *group in @[@1, @5, @6, @9]) {
      if ([part rangeAtIndex:group.unsignedIntegerValue].location != NSNotFound) keyRange = [part rangeAtIndex:group.unsignedIntegerValue];
    }
    for (NSNumber *group in @[@2, @3, @4, @7, @8, @10]) {
      if ([part rangeAtIndex:group.unsignedIntegerValue].location != NSNotFound) valueRange = [part rangeAtIndex:group.unsignedIntegerValue];
    }
    NSString *key = [text substringWithRange:keyRange];
    NSString *value = [text substringWithRange:valueRange];
    if (!CredentialKey(key) && !ShatterCredentialValue(value)) continue;
    NSString *before = [text substringWithRange:NSMakeRange(end, valueRange.location - end)];
    NSUInteger offset = 0;
    NSString *safe = SealTemplate(before, &offset, 0, NO, seals, 0, error);
    if (!safe) return nil;
    [body appendString:safe];
    offset = 0;
    NSString *reference = SealTemplate(value, &offset, 0, YES, seals, 0, error);
    if (!reference) return nil;
    [body appendString:reference];
    end = NSMaxRange(valueRange);
  }
  NSString *tail = SealTemplate(text, &end, 0, NO, seals, 0, error);
  if (!tail) return nil;
  [body appendString:tail];
  return body;
}

static NSDictionary *ImportUploader(NSDictionary *input, ShatterError error) {
  NSData *bytes = [String(input[@"source"]) dataUsingEncoding:NSUTF8StringEncoding];
  if (!bytes.length) {
    NSString *path = String(input[@"path"]);
    if (!path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give an absolute uploader file path.");
    NSDictionary *info = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    if (!info) return ShatterFail(error, @"not-found", @"The uploader file could not be opened.");
    if (![info.fileType isEqual:NSFileTypeRegular] || info.fileSize > 256 * 1024) {
      return ShatterFail(error, @"usage", @"The uploader must be a regular JSON file no larger than 256 KB.");
    }
    bytes = [NSData dataWithContentsOfFile:path options:NSDataReadingUncached error:nil];
  }
  id source = bytes && bytes.length <= 256 * 1024 ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
  if (![source isKindOfClass:NSDictionary.class]) return ShatterFail(error, @"usage", @"The uploader file must contain one JSON object.");
  if ([[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] containsString:@"REPLACE_CREDENTIAL"])
    return ShatterFail(error, @"permission", @"Replace the omitted credentials before importing.");
  if (source[@"Storage"]) return ShatterStoreProfile(source, input, error);
  ShatterSeals *seals = [ShatterSeals new];
  seals.pending = [NSMutableDictionary dictionary];
  seals.origin = TemplateOrigin(String(source[@"RequestURL"]) ?: @"");
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  NSArray *links = @[@"RequestURL", @"URL", @"ThumbnailURL", @"DeletionURL"];
  for (NSString *key in @[@"Version", @"Name", @"DestinationType", @"RequestMethod", @"RequestURL",
         @"Body", @"FileFormName", @"URL", @"ThumbnailURL", @"DeletionURL", @"ErrorMessage", @"RegexList"]) {
    id value = source[key];
    if (!value || value == NSNull.null) continue;
    if (![value isKindOfClass:[key isEqual:@"RegexList"] ? NSArray.class : NSString.class]) {
      return ShatterFail(error, @"usage", @"An uploader setting has the wrong type.");
    }
    if ([value isKindOfClass:NSString.class] && [value containsString:@"{shatter-"]) {
      return ShatterFail(error, @"usage", @"Import an original SXCU file. Shatter Keychain references are local.");
    }
    if ([links containsObject:key]) {
      NSString *safe = SealURL(value, seals, error);
      if (!safe) return nil;
      result[key] = safe;
    } else result[key] = value;
  }
  NSArray *plain = source[@"PlainInputs"];
  if (plain) {
    if (![plain isKindOfClass:NSArray.class] || plain.count > 32)
      return ShatterFail(error, @"usage", @"PlainInputs must be a list of up to 32 prompt labels.");
    for (id label in plain) {
      if (!String(label).length || [label containsString:@"{shatter-"])
        return ShatterFail(error, @"usage", @"Give a nonempty plain input label.");
    }
    result[@"PlainInputs"] = plain;
  }
  seals.plainInputs = plain;
  for (NSString *key in @[@"Parameters", @"Headers", @"Arguments"]) {
    id values = source[key];
    if (!values || values == NSNull.null) continue;
    if (![values isKindOfClass:NSDictionary.class] || [values count] > 64) {
      return ShatterFail(error, @"usage", @"Request fields must be objects with at most 64 entries.");
    }
    NSMutableDictionary *sealed = [NSMutableDictionary dictionary];
    for (NSString *name in values) {
      NSString *value = String(values[name]);
      if (!value || value.length > 16384) return ShatterFail(error, @"usage", @"A request field must contain at most 16 KB of text.");
      NSUInteger at = 0;
      BOOL protect = CredentialKey(name) || [name containsString:@"%"] ||
        ShatterCredentialValue([value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]);
      NSString *reference = SealTemplate(value, &at, 0, protect, seals, 0, error);
      if (!reference) return nil;
      sealed[name] = reference;
    }
    result[key] = sealed;
  }
  seals.plainInputs = nil;
  id raw = source[@"Data"] ?: source[@"RequestBody"];
  if (raw && raw != NSNull.null) {
    NSString *rawText = String(raw);
    if (!rawText) return ShatterFail(error, @"usage", @"The request body template must be text.");
    NSString *reference = SealBody(rawText, seals, error);
    if (!reference) return nil;
    result[@"Data"] = reference;
  }
  if (!String(result[@"Name"]).length) {
    NSString *host = [NSURL URLWithString:seals.origin ?: @""].host;
    if (host.length) result[@"Name"] = host;
  }
  if (!SaveSeals(seals, input, error)) return nil;
  return @{@"spec": result, @"accounts": seals.pending.allKeys};
}

NSString *ShatterEncode(NSString *value) {
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
  return [value stringByAddingPercentEncodingWithAllowedCharacters:allowed];
}

static BOOL ShortSecret(NSString *value) {
  if (value.length < 4) return NO;
  NSUInteger kinds = 0;
  for (NSString *kind in @[@"[a-z]", @"[A-Z]", @"[0-9]", @"[^A-Za-z0-9]"]) {
    if ([value rangeOfString:kind options:NSRegularExpressionSearch].location != NSNotFound) kinds++;
  }
  return kinds > 1 || [value rangeOfString:@"^[0-9]{6,}$" options:NSRegularExpressionSearch].location != NSNotFound;
}

static void Remember(NSMutableSet *values, NSString *value) {
  NSString *trimmed = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmed.length < 8) {
    if (!ShortSecret(trimmed)) return;
    for (NSString *form in @[trimmed, ShatterEncode(trimmed) ?: trimmed]) {
      NSString *pattern = [NSString stringWithFormat:@"(?<![A-Za-z0-9])%@(?![A-Za-z0-9])", [NSRegularExpression escapedPatternForString:form]];
      NSRegularExpression *match = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
      if (match) [values addObject:match];
    }
    return;
  }
  [values addObject:value];
  NSString *decoded = value.stringByRemovingPercentEncoding;
  if (decoded.length && ![decoded isEqual:value]) [values addObject:decoded];
  NSData *jsonData = [NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingFragmentsAllowed error:nil];
  NSString *json = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
  if (json.length > 2) [values addObject:[json substringWithRange:NSMakeRange(1, json.length - 2)]];
  NSString *encoded = ShatterEncode(value);
  if (encoded.length) [values addObject:encoded];
  for (NSString *prefix in @[@"Bearer ", @"Basic ", @"Token "]) {
    if ([value.lowercaseString hasPrefix:prefix.lowercaseString]) {
      NSString *part = [value substringFromIndex:prefix.length];
      if (part.length >= 8) {
        [values addObject:part];
        NSString *escaped = ShatterEncode(part);
        if (escaped.length) [values addObject:escaped];
      }
    }
  }
}

static NSString *ResolveDepth(NSString *value, NSMutableSet *used, NSString *origin, NSUInteger depth, ShatterError error) {
  if (depth > 24) {
    return ShatterFail(error, @"usage", @"The request template is nested too deeply.");
  }
  NSMutableString *out = [NSMutableString string];
  NSUInteger start = 0;
  while (start < value.length) {
    NSRange remaining = NSMakeRange(start, value.length - start);
    NSRange match = [value rangeOfString:SecretPrefix options:0 range:remaining];
    NSRange base64 = [value rangeOfString:Base64Prefix options:0 range:remaining];
    NSRange literal = [value rangeOfString:LiteralPrefix options:0 range:remaining];
    if (literal.location < match.location && literal.location < base64.location) {
      [out appendString:[value substringWithRange:NSMakeRange(start, literal.location - start)]];
      NSUInteger first = NSMaxRange(literal);
      NSRange end = [value rangeOfString:@"}" options:0 range:NSMakeRange(first, value.length - first)];
      NSString *coded = end.location == NSNotFound ? nil : [value substringWithRange:NSMakeRange(first, end.location - first)];
      NSData *bytes = coded ? [[NSData alloc] initWithBase64EncodedString:coded options:0] : nil;
      NSString *text = bytes ? [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] : nil;
      if (!text) {
        return ShatterFail(error, @"usage", @"A request literal is invalid.");
      }
      [out appendString:text];
      start = NSMaxRange(end);
      continue;
    }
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
        return ShatterFail(error, @"usage", @"A Base64 expression is unclosed.");
      }
      NSUInteger previous = used.count;
      NSString *text = ResolveDepth([value substringWithRange:NSMakeRange(first, at - first)], used, origin, depth + 1, error);
      if (!text) return nil;
      if (used.count > previous) {
        NSRange separator = [text rangeOfString:@":"];
        if (separator.location != NSNotFound) Remember(used, [text substringFromIndex:NSMaxRange(separator)]);
      }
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
      return ShatterFail(error, @"usage", @"A Keychain reference is invalid.");
    }
    OSStatus status;
    NSData *data = ReadSecret(name, &status);
    id entry = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSString *secret = [entry isKindOfClass:NSDictionary.class] ? String(entry[@"value"]) : nil;
    if (!secret.length) {
      return ShatterFail(error, status == errSecItemNotFound ? @"not-found" : @"permission", @"A required Keychain item is unavailable. Reimport the uploader if needed.");
    }
    if (!origin || ![String(entry[@"origin"]) isEqual:origin]) {
      return ShatterFail(error, @"permission", @"An uploader credential belongs to a different request origin.");
    }
    start = NSMaxRange(end);
    if (![secret hasSuffix:@"/"] || start == value.length) Remember(used, secret);
    [out appendString:secret];
  }
  return out;
}

static NSString *Resolve(NSString *value, NSMutableSet *used, NSString *origin, ShatterError error) {
  return ResolveDepth(value, used, origin, 0, error);
}

NSDictionary *ShatterReadStore(NSString *scope, NSString *reference, ShatterError error) {
  if (![reference hasPrefix:@"{shatter-keychain:sxcu-"] || ![reference hasSuffix:@"}"] ||
      !Account([reference substringWithRange:NSMakeRange(SecretPrefix.length, reference.length - SecretPrefix.length - 1)])) {
    return ShatterFail(error, @"permission", @"Import the original storage credentials.");
  }
  NSString *value = Resolve(reference, [NSMutableSet set], scope, error);
  if (!value) return nil;
  id result = [NSJSONSerialization JSONObjectWithData:[value dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
  if (![result isKindOfClass:NSDictionary.class]) return ShatterFail(error, @"permission", @"Reimport the storage credentials.");
  return result;
}

static NSDictionary *ResolvedFields(id value, NSMutableSet *used, NSString *origin, ShatterError error) {
  if (!value || value == NSNull.null) return @{};
  if (![value isKindOfClass:NSDictionary.class]) return ShatterFail(error, @"usage", @"Request fields must be an object.");
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in value) {
    NSString *entry = String(value[key]);
    if (!entry) return ShatterFail(error, @"usage", @"Request field values must be text.");
    NSString *resolved = Resolve(entry, used, origin, error);
    if (!resolved) return nil;
    result[key] = resolved;
  }
  return result;
}

static NSString *Redacted(NSString *value, NSSet *used) {
  NSSet *whole = [used objectsPassingTest:^BOOL(id secret, BOOL *stop) { return [secret isKindOfClass:NSString.class]; }];
  NSArray *ordered = [whole.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
    if (a.length == b.length) return NSOrderedSame;
    return a.length > b.length ? NSOrderedAscending : NSOrderedDescending;
  }];
  NSMutableString *text = [value mutableCopy];
  for (NSString *secret in ordered) {
    [text replaceOccurrencesOfString:secret withString:@"[redacted]" options:NSLiteralSearch range:NSMakeRange(0, text.length)];
  }
  for (id secret in used) {
    if (![secret isKindOfClass:NSRegularExpression.class]) continue;
    [secret replaceMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@"[redacted]"];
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

static NSData *RequestBody(NSDictionary *input, NSDictionary *fields, NSString *__strong *contentType, NSMutableSet *used, NSString *origin, ShatterError error) {
  NSString *kind = String(input[@"body"]) ?: @"None";
  if ([kind isEqual:@"None"]) return NSData.data;
  if ([kind isEqual:@"FormURLEncoded"]) {
    NSMutableArray *pairs = [NSMutableArray array];
    for (NSString *key in fields) {
      [pairs addObject:[NSString stringWithFormat:@"%@=%@", ShatterEncode(key), ShatterEncode(fields[key])]];
    }
    *contentType = @"application/x-www-form-urlencoded";
    return [[pairs componentsJoinedByString:@"&"] dataUsingEncoding:NSUTF8StringEncoding];
  }
  NSString *file = String(input[@"file"]);
  NSString *text = Resolve(String(input[@"data"]) ?: @"", used, origin, error);
  if (!text) return nil;
  NSData *fileBytes = nil;
  if (file.length) {
    if (!file.isAbsolutePath) {
      return ShatterFail(error, @"usage", @"Give an absolute upload file path.");
    }
    NSDictionary *info = [NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if (![info.fileType isEqual:NSFileTypeRegular] || info.fileSize > MaxUpload) {
      return ShatterFail(error, @"refused", @"The upload must be a regular file no larger than 128 MB.");
    }
    fileBytes = [NSData dataWithContentsOfFile:file options:NSDataReadingMappedIfSafe error:nil];
    if (!fileBytes || fileBytes.length > MaxUpload) {
      return ShatterFail(error, @"failed", @"Shatter could not read the upload file.");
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
    return ShatterFail(error, @"usage", @"The upload body type is unknown.");
  }
  NSString *boundary = NSUUID.UUID.UUIDString;
  *contentType = [@"multipart/form-data; boundary=" stringByAppendingString:boundary];
  NSMutableData *body = [NSMutableData data];
  for (NSString *key in fields) {
    if (!SafeLine(key)) {
      return ShatterFail(error, @"usage", @"A multipart field name is invalid.");
    }
    Append(body, [NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", boundary, QuotePart(key), fields[key]]);
  }
  if (fileBytes) {
    NSString *name = String(input[@"fileField"]);
    NSString *filename = String(input[@"filename"]) ?: file.lastPathComponent;
    if (!name.length || !filename.length || !SafeLine(name) || !SafeLine(filename)) {
      return ShatterFail(error, @"usage", @"Give a valid multipart file field and file name.");
    }
    NSString *mime = [UTType typeWithFilenameExtension:filename.pathExtension].preferredMIMEType ?: @"application/octet-stream";
    Append(body, [NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"; filename=\"%@\"\r\nContent-Type: %@\r\n\r\n", boundary, QuotePart(name), QuotePart(filename), mime]);
    [body appendData:fileBytes];
    Append(body, @"\r\n");
  }
  Append(body, [NSString stringWithFormat:@"--%@--\r\n", boundary]);
  return body;
}

static BOOL CaptureCurrent(NSDictionary *source, ShatterError error);

@interface ShatterTransfer : NSObject <NSURLSessionDataDelegate, NSURLSessionTaskDelegate>
@property(nonatomic) NSMutableData *reply;
@property(nonatomic) dispatch_semaphore_t done;
@property(nonatomic) NSURL *origin;
@property(nonatomic) NSString *identifier;
@property(nonatomic) NSError *failure;
@property(nonatomic) BOOL notConnected;
@property(nonatomic) BOOL sensitive;
@property(nonatomic) BOOL statusOnly;
@property(nonatomic) NSInteger redirects;
@property(nonatomic) NSDictionary *uploadSource;
@property(nonatomic) int64_t lastProgress;
@end

@implementation ShatterTransfer
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
  willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
  completionHandler:(void (^)(NSURLRequest *))complete {
  BOOL allowed = !self.statusOnly && ++self.redirects <= 5 && AllowedURL(request.URL) &&
    (SameOrigin(self.origin, request.URL) ||
     (!self.sensitive && [request.HTTPMethod isEqual:@"GET"] && [request.URL.scheme isEqual:@"https"]));
  int lock = -1;
  NSError *failure = nil;
  if (allowed && !ShatterBeginCapturePublication(self.uploadSource, &lock, YES, &failure)) {
    self.failure = failure;
    allowed = NO;
  }
  complete(allowed ? request : nil);
  if (lock >= 0) close(lock);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
  didSendBodyData:(int64_t)bytes totalBytesSent:(int64_t)sent totalBytesExpectedToSend:(int64_t)total {
  if (sent != total && sent - self.lastProgress < 262144) return;
  self.lastProgress = sent;
  ShatterEmit(@"share.progress", @{@"id": self.identifier, @"bytes": @(sent), @"total": @(total)});
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
  if (self.statusOnly) return;
  if (self.reply.length + data.length > MaxReply) {
    self.failure = ShatterRefusal(@"refused", @"The server reply exceeds 2 MB.");
    [task cancel];
    return;
  }
  [self.reply appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
  if (!self.failure && error) {
    self.notConnected = [error.domain isEqual:NSURLErrorDomain] && !self.redirects &&
      (error.code == NSURLErrorCannotConnectToHost || error.code == NSURLErrorCannotFindHost ||
       error.code == NSURLErrorDNSLookupFailed || error.code == NSURLErrorNotConnectedToInternet);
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
static NSMutableDictionary<NSString *, NSProgress *> *Pipes;

static BOOL TransferBusy(NSString *identifier) {
  return Transfers.count + Pipes.count >= 8 || Transfers[identifier] || Pipes[identifier];
}

static NSArray *CaptureIdentity(NSString *path, BOOL directory) {
  struct stat info;
  if (lstat(path.fileSystemRepresentation, &info)) return errno == ENOENT ? @[] : nil;
  if (directory) return S_ISDIR(info.st_mode) ? @[@(info.st_dev), @(info.st_ino)] : nil;
  if (!S_ISREG(info.st_mode)) return nil;
  return @[@(info.st_dev), @(info.st_ino), @(info.st_size), @(info.st_mtimespec.tv_sec), @(info.st_mtimespec.tv_nsec),
    @(info.st_ctimespec.tv_sec), @(info.st_ctimespec.tv_nsec)];
}

static NSArray *CaptureIdentities(NSDictionary *source) {
  NSString *dir = String(source[@"dir"]);
  NSString *original = String(source[@"original"]);
  if (!dir.length || !original.length) return nil;
  NSArray *folder = CaptureIdentity(dir, YES);
  NSArray *media = CaptureIdentity(original, NO);
  if (!folder.count || !media.count) return nil;
  NSArray *edit = CaptureIdentity([dir stringByAppendingPathComponent:@"edit.json"], NO);
  NSArray *history = CaptureIdentity([dir stringByAppendingPathComponent:@"edit-history.json"], NO);
  NSArray *moved = CaptureIdentity([dir stringByAppendingPathComponent:@"move-revision"], NO);
  return edit && history && moved ? @[folder, media, edit, history, moved] : nil;
}

static BOOL CaptureCurrent(NSDictionary *source, ShatterError error) {
  if (!source.count) return YES;
  NSArray *current = CaptureIdentities(source);
  BOOL same = [current isEqual:source[@"identities"]];
  NSDictionary *naming = source[@"naming"];
  if (same && [naming isKindOfClass:NSDictionary.class] && naming.count) {
    NSString *path = [String(source[@"dir"]) stringByAppendingPathComponent:@"meta.json"];
    NSData *data = [NSData dataWithContentsOfFile:path];
    id record = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    same = [record isKindOfClass:NSDictionary.class];
    if (same) {
      for (NSString *field in naming) {
        if (![(String(record[field]) ?: @"") isEqual:naming[field]]) { same = NO; break; }
      }
    }
  }
  if (same) return YES;
  NSString *message = [NSString stringWithFormat:@"Capture %@ changed. Start again with the current picture.", source[@"id"]];
  ShatterFail(error, @"conflict", message);
  return NO;
}

BOOL ShatterBeginCapturePublication(NSDictionary *source, int *lock, BOOL wait, ShatterError error) {
  *lock = -1;
  if (![source isKindOfClass:NSDictionary.class] || !source.count) return YES;
  NSString *root = String(source[@"home"]);
  NSString *path = [root stringByAppendingPathComponent:@"run/state.lock"];
  int fd = open(path.fileSystemRepresentation, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + 1;
  BOOL held = NO;
  if (fd >= 0) {
    for (;;) {
      if (!flock(fd, LOCK_EX | LOCK_NB)) { held = YES; break; }
      if (!wait || errno != EWOULDBLOCK || NSProcessInfo.processInfo.systemUptime >= until) break;
      usleep(2000);
    }
  }
  struct stat journal;
  NSString *restore = [root stringByAppendingPathComponent:@"run/restore"];
  if (!held || !lstat(restore.fileSystemRepresentation, &journal) || errno != ENOENT) {
    if (fd >= 0) close(fd);
    ShatterFail(error, @"busy", @"Shatter is updating the library. Try again.");
    return NO;
  }
  if (!CaptureCurrent(source, error)) {
    close(fd);
    return NO;
  }
  *lock = fd;
  return YES;
}

void ShatterEndCapturePublication(int *lock) {
  if (*lock >= 0) close(*lock);
}

static NSDictionary *PerformHTTP(NSURLRequest *request, NSData *body, NSString *identifier, double seconds, double deadline, NSSet *used, NSDictionary *source, ShatterError error);

BOOL ShatterTransferCancelled(NSString *identifier) {
  if (!identifier.length) return NO;
  [TransferLock lock];
  BOOL cancelled = Pipes[identifier].cancelled;
  [TransferLock unlock];
  return cancelled;
}

static NSDictionary *Send(NSDictionary *input, ShatterError error) {
  NSNumber *limit = [input[@"wait_ns"] isKindOfClass:NSNumber.class] ? input[@"wait_ns"] : nil;
  double budget = MIN(limit.unsignedLongLongValue, 120 * NSEC_PER_SEC) / (double)NSEC_PER_SEC;
  double deadline = budget > 0 ? NSProcessInfo.processInfo.systemUptime + budget : 0;
  NSMutableSet<NSString *> *used = [NSMutableSet set];
  NSString *urlTemplate = String(input[@"url"]) ?: @"";
  NSString *origin = TemplateOrigin(urlTemplate);
  NSString *rawURL = Resolve(urlTemplate, used, origin, error);
  if (!rawURL) return nil;
  NSURLComponents *url = [NSURLComponents componentsWithString:rawURL];
  NSString *resolvedOrigin = ShatterOrigin(url.URL);
  if (!resolvedOrigin) return ShatterFail(error, @"usage", @"Give an HTTPS upload URL or a local mock URL.");
  if (used.count && ![origin isEqual:resolvedOrigin]) {
    return ShatterFail(error, @"permission", @"Credentials cannot change an upload's request origin.");
  }
  NSDictionary *parameters = ResolvedFields(input[@"parameters"], used, resolvedOrigin, error);
  NSDictionary *headers = parameters ? ResolvedFields(input[@"headers"], used, resolvedOrigin, error) : nil;
  NSDictionary *fields = headers ? ResolvedFields(input[@"fields"], used, resolvedOrigin, error) : nil;
  if (!fields) return nil;
  if (parameters.count) {
    NSMutableArray *query = [NSMutableArray array];
    if (url.percentEncodedQuery.length) [query addObject:url.percentEncodedQuery];
    for (NSString *key in parameters) {
      [query addObject:[NSString stringWithFormat:@"%@=%@", ShatterEncode(key), ShatterEncode(parameters[key])]];
    }
    url.percentEncodedQuery = [query componentsJoinedByString:@"&"];
  }
  NSString *method = String(input[@"method"]) ?: @"GET";
  if (![@[@"GET", @"POST", @"PUT", @"PATCH", @"DELETE"] containsObject:method]) {
    return ShatterFail(error, @"usage", @"The upload HTTP method is unknown.");
  }
  NSString *contentType = nil;
  NSData *body = RequestBody(input, fields, &contentType, used, resolvedOrigin, error);
  if (!body) return nil;
  for (id entry in input[@"private"]) {
    NSString *answer = String(entry);
    if (answer.length) {
      [used addObject:answer];
      [used addObject:ShatterEncode(answer) ?: answer];
    }
    Remember(used, answer ?: @"");
  }
  if (body.length && [method isEqual:@"GET"]) return ShatterFail(error, @"usage", @"GET uploads require a body-free configuration.");
  if (body.length > MaxUpload) return ShatterFail(error, @"refused", @"The upload body exceeds 128 MB.");
  double seconds = [input[@"timeout"] isKindOfClass:NSNumber.class] ? [input[@"timeout"] doubleValue] : 30;
  if (!isfinite(seconds) || seconds < 1 || seconds > 120) return ShatterFail(error, @"usage", @"Use an upload timeout from 1 to 120 seconds.");
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url.URL];
  request.HTTPMethod = method;
  if (contentType) [request setValue:contentType forHTTPHeaderField:@"Content-Type"];
  NSCharacterSet *headerChars = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$%&'*+-.^`_|~"];
  for (NSString *key in headers) {
    if (!key.length || [key rangeOfCharacterFromSet:headerChars.invertedSet].location != NSNotFound || !SafeLine(headers[key])) {
      return ShatterFail(error, @"usage", @"An HTTP header name or value is invalid.");
    }
    if ([key caseInsensitiveCompare:@"Content-Length"] == NSOrderedSame) {
      if (![headers[key] isEqual:[@(body.length) stringValue]]) return ShatterFail(error, @"usage", @"Content-Length must match the encoded body.");
      continue;
    }
    if ([key caseInsensitiveCompare:@"Transfer-Encoding"] == NSOrderedSame) {
      return ShatterFail(error, @"usage", @"NSURLSession sets Transfer-Encoding.");
    }
    [request setValue:headers[key] forHTTPHeaderField:key];
  }
  return PerformHTTP(request, body, String(input[@"id"]), seconds, deadline, used, input[@"upload_source"], error);
}

static NSDictionary *PerformHTTP(NSURLRequest *request, NSData *body, NSString *identifier, double seconds, double deadline, NSSet *used, NSDictionary *source, ShatterError error) {
  if (deadline && deadline <= NSProcessInfo.processInfo.systemUptime)
    return ShatterFail(error, @"timeout", @"The upload reached its time limit.");
  NSURLSessionConfiguration *configuration = ShatterSessionConfiguration(seconds);
  configuration.HTTPShouldSetCookies = NO;
  configuration.timeoutIntervalForRequest = seconds;
  ShatterTransfer *transfer = [ShatterTransfer new];
  transfer.reply = [NSMutableData data];
  transfer.done = dispatch_semaphore_create(0);
  transfer.origin = request.URL;
  transfer.statusOnly = !used;
  transfer.uploadSource = source;
  transfer.identifier = identifier ?: NSUUID.UUID.UUIDString;
  if (!Account(transfer.identifier)) return ShatterFail(error, @"usage", @"Give a valid transfer identifier.");
  transfer.sensitive = used.count || body.length || request.allHTTPHeaderFields.count || request.URL.query.length;
  NSURLSession *session = [NSURLSession sessionWithConfiguration:configuration delegate:transfer delegateQueue:nil];
  NSURLSessionTask *task = body.length ? [session uploadTaskWithRequest:request fromData:body] : [session dataTaskWithRequest:request];
  [TransferLock lock];
  BOOL busy = TransferBusy(transfer.identifier);
  if (!busy) Transfers[transfer.identifier] = task;
  [TransferLock unlock];
  if (busy) {
    [session invalidateAndCancel];
    return ShatterFail(error, @"busy", @"The transfer is already running or all upload slots are in use.");
  }
  int lock = -1;
  if (!ShatterBeginCapturePublication(source, &lock, YES, error)) {
    [session invalidateAndCancel];
    [TransferLock lock];
    [Transfers removeObjectForKey:transfer.identifier];
    [TransferLock unlock];
    return nil;
  }
  [task resume];
  if (lock >= 0) close(lock);
  double left = deadline ? MAX(0, deadline - NSProcessInfo.processInfo.systemUptime) : seconds + 1;
  BOOL expired = dispatch_semaphore_wait(transfer.done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(left * NSEC_PER_SEC))) != 0;
  if (expired) [session invalidateAndCancel];
  else [session finishTasksAndInvalidate];
  [TransferLock lock];
  [Transfers removeObjectForKey:transfer.identifier];
  [TransferLock unlock];
  NSError *failure = expired ? ShatterRefusal(@"timeout", @"The server took too long to answer.") : transfer.failure;
  if (failure) {
    if (task.countOfBytesSent > 0) {
      if (!used) return @{@"code":failure.domain, @"error":failure.localizedDescription, @"sent":@(task.countOfBytesSent)};
      return @{@"code":failure.domain, @"error":failure.localizedDescription, @"unconfirmed":@YES};
    }
    if (transfer.notConnected && !expired) {
      return @{@"code":@"failed", @"error":failure.localizedDescription, @"not_connected":@YES};
    }
    if (used) return @{@"code":failure.domain, @"error":failure.localizedDescription, @"unconfirmed":@YES};
    if (error) *error = failure;
    return nil;
  }
  NSHTTPURLResponse *response = (NSHTTPURLResponse *)task.response;
  if (![response isKindOfClass:NSHTTPURLResponse.class]) return ShatterFail(error, @"failed", @"The server did not return HTTP.");
  if (!used) return @{@"status":@(response.statusCode)};
  NSString *reply = [[NSString alloc] initWithData:transfer.reply encoding:NSUTF8StringEncoding] ?: @"";
  NSMutableDictionary *responseHeaders = [NSMutableDictionary dictionary];
  [response.allHeaderFields enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
    if ([key isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) {
      NSString *name = [key lowercaseString];
      if (![@[@"set-cookie", @"authorization", @"proxy-authorization"] containsObject:name] &&
          [Redacted(name, used) isEqual:name]) responseHeaders[name] = Redacted(value, used);
    }
  }];
  return @{@"id": transfer.identifier, @"redirected":@(transfer.redirects > 0), @"status": @(response.statusCode), @"headers": responseHeaders,
    @"body": Redacted(reply, used), @"url": Redacted(response.URL.absoluteString ?: @"", used)};
}

NSDictionary *ShatterStorageHTTP(NSURLRequest *request, NSData *body, NSString *identifier, double seconds, NSDictionary *source, ShatterError error) {
  return PerformHTTP(request, body, identifier, seconds, 0, nil, source, error);
}

static NSDictionary *SealLink(NSDictionary *input, ShatterError error) {
  NSString *url = String(input[@"url"]) ?: @"";
  if (url.length > MaxLink) return ShatterFail(error, @"refused", @"The deletion link is too long to keep.");
  if ([url containsString:@"[redacted]"] || [url containsString:@"%5Bredacted%5D"]) {
    return ShatterFail(error, @"refused", @"The host returned a deletion link containing an echoed uploader credential.");
  }
  NSString *origin = TemplateOrigin(url);
  NSString *unsealed = Resolve(url, [NSMutableSet set], origin, error);
  if (!unsealed) return nil;
  NSURLComponents *link = [NSURLComponents componentsWithString:unsealed];
  if (!origin || ![ShatterOrigin(link.URL) isEqual:origin]) {
    return ShatterFail(error, @"usage", @"The deletion link needs a valid fixed origin.");
  }
  NSMutableString *tail = [NSMutableString stringWithString:link.percentEncodedPath ?: @""];
  if ([tail hasPrefix:@"/"]) [tail deleteCharactersInRange:NSMakeRange(0, 1)];
  if (link.percentEncodedQuery.length) [tail appendFormat:@"?%@", link.percentEncodedQuery];
  if (link.percentEncodedFragment.length) [tail appendFormat:@"#%@", link.percentEncodedFragment];
  if (!tail.length) return @{@"link": [origin stringByAppendingString:@"/"]};
  ShatterSeals *seals = [ShatterSeals new];
  seals.origin = origin;
  seals.pending = [NSMutableDictionary dictionary];
  NSString *ref = Seal(tail, seals, error);
  if (!ref || !SaveSeals(seals, input, error)) return nil;
  return @{@"link": [NSString stringWithFormat:@"%@/%@", origin, ref]};
}

static ShatterOp const RemoveAccounts = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  id names = input[@"accounts"];
  if (![names isKindOfClass:NSArray.class] || [names count] > 256) return ShatterFail(error, @"usage", @"A credential journal is invalid.");
  for (id value in names) {
    NSString *name = String(value);
    if (!Account(name) || ![name hasPrefix:@"sxcu-"]) return ShatterFail(error, @"usage", @"A credential reference is invalid.");
  }
  NSUInteger removed = 0;
  for (NSString *name in names) {
    OSStatus status = RemoveSecret(name);
    if (status == errSecSuccess) removed++;
    if (status != errSecSuccess && status != errSecItemNotFound) {
      return ShatterFail(error, @"permission", @"Shatter could not remove uploader credentials while the Keychain was unavailable.");
    }
  }
  return @{@"changed":@(removed > 0), @"removed":@(removed)};
};

static NSDictionary *Extract(NSDictionary *input, ShatterError error) {
  NSString *text = String(input[@"text"]) ?: @"";
  NSString *pattern = String(input[@"pattern"]) ?: @"";
  if (text.length > MaxReply || !pattern.length || pattern.length > 8192) {
    return ShatterFail(error, @"usage", @"The response expression is missing or too long.");
  }
  NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
  if (!regex) return ShatterFail(error, @"usage", @"The response regular expression is invalid.");
  if ([input[@"check"] isEqual:@YES]) return @{@"groups":@(regex.numberOfCaptureGroups)};
  NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 0.25;
  __block NSTextCheckingResult *found = nil;
  __block BOOL expired = NO;
  [regex enumerateMatchesInString:text options:NSMatchingReportProgress range:NSMakeRange(0, text.length)
    usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
      if (match) { found = match; *stop = YES; }
      else if (NSProcessInfo.processInfo.systemUptime >= deadline) { expired = YES; *stop = YES; }
    }];
  if (expired) return ShatterFail(error, @"timeout", @"The response regular expression took too long.");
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
  return @{@"matched":@YES, @"value": range.location == NSNotFound ? @"" : [text substringWithRange:range]};
}

static ShatterOp const RewriteLink = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *pattern = String(input[@"link_pattern"]) ?: @"";
  NSString *replacement = String(input[@"link_replacement"] ?: @"");
  if (!replacement || (input[@"url"] && !String(input[@"url"]))) {
    return ShatterFail(error, @"usage", @"Give the replacement and link as text.");
  }
  if (!pattern.length || pattern.length > 512 || replacement.length > 1024 ||
      !SafeLine(pattern) || !SafeLine(replacement)) {
    return ShatterFail(error, @"usage", @"Give a link pattern up to 512 characters and a replacement up to 1024.");
  }
  NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
  if (!regex) return ShatterFail(error, @"usage", @"The link regular expression is invalid.");
  NSString *url = String(input[@"url"]);
  if (!url) return @{@"valid":@YES};
  const NSUInteger limit = MaxLink;
  if (url.length > limit) return ShatterFail(error, @"refused", @"The upload link is too long to rewrite.");
  NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 0.25;
  NSMutableString *output = [NSMutableString string];
  __block NSUInteger cursor = 0;
  __block BOOL expired = NO, oversized = NO, failed = NO;
  [regex enumerateMatchesInString:url options:NSMatchingReportProgress | NSMatchingReportCompletion range:NSMakeRange(0, url.length)
    usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
      if (flags & NSMatchingInternalError) { failed = YES; *stop = YES; return; }
      if (NSProcessInfo.processInfo.systemUptime >= deadline) { expired = YES; *stop = YES; return; }
      if (!match) return;
      NSRange range = match.range;
      NSString *piece = [regex replacementStringForResult:match inString:url offset:0 template:replacement];
      NSUInteger prefix = range.location - cursor;
      if (output.length + prefix + piece.length > limit) { oversized = YES; *stop = YES; return; }
      [output appendString:[url substringWithRange:NSMakeRange(cursor, prefix)]];
      [output appendString:piece];
      cursor = NSMaxRange(range);
    }];
  if (expired) return ShatterFail(error, @"timeout", @"The link regular expression took too long.");
  if (failed) return ShatterFail(error, @"refused", @"The link regular expression could not finish.");
  if (oversized || output.length + url.length - cursor > limit) return ShatterFail(error, @"refused", @"The rewritten link is too long.");
  [output appendString:[url substringFromIndex:cursor]];
  return @{@"url":output};
};

void ShatterOpenNet(void) {
  ShatterOpenStore();
  TransferLock = [NSLock new];
  Transfers = [NSMutableDictionary dictionary];
  Pipes = [NSMutableDictionary dictionary];
  ShatterRegister(@"secret.sftp-start", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *identifier = String(input[@"id"]);
    if (!Account(identifier)) return ShatterFail(error, @"usage", @"Give a valid transfer identifier.");
    NSProgress *pipe = [NSProgress discreteProgressWithTotalUnitCount:[input[@"total"] longLongValue]];
    if ([input[@"waiting"] isEqual:@YES]) pipe.kind = @"waiting";
    [pipe setUserInfoObject:String(input[@"storage"]) ?: @"sftp" forKey:@"storage"];
    [TransferLock lock];
    BOOL busy = TransferBusy(identifier);
    if (!busy) Pipes[identifier] = pipe;
    [TransferLock unlock];
    if (busy) return ShatterFail(error, @"busy", @"The transfer is already running or all upload slots are in use.");
    return @{};
  });
  ShatterRegister(@"secret.sftp-end", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    [TransferLock lock];
    [Pipes removeObjectForKey:input[@"id"]];
    [TransferLock unlock];
    return @{};
  });
  ShatterRegister(@"net.xml", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *source = String(input[@"source"]);
    if (!source.length || source.length > 262144 || [source containsString:@"<!DOCTYPE"] || [source containsString:@"<!ENTITY"])
      return ShatterFail(error, @"usage", @"Use XML without a document type or entities.");
    NSXMLDocument *doc = ShatterXML(source);
    if (!doc.rootElement) return ShatterFail(error, @"usage", @"Check the XML.");
    return @{@"source":[doc XMLStringWithOptions:NSXMLNodePrettyPrint]};
  });
  ShatterRegister(@"net.snapshot", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    int source = open([String(input[@"path"]) fileSystemRepresentation], O_RDONLY | O_NONBLOCK | O_NOFOLLOW_ANY | O_CLOEXEC);
    struct stat info;
    BOOL ok = source >= 0 && !fstat(source, &info) && S_ISREG(info.st_mode) && info.st_nlink == 1 &&
      (!input[@"size"] || info.st_size == [input[@"size"] longLongValue]);
    if (ok && input[@"out"]) {
      int output = open([String(input[@"out"]) fileSystemRepresentation], O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
      ok = output >= 0 && !fcopyfile(source, output, NULL, COPYFILE_DATA);
      if (output >= 0) close(output);
    }
    if (source >= 0) close(source);
    return ok ? @{} : ShatterFail(error, @"conflict", @"Choose regular files without links and check the folder again.");
  });
  ShatterRegister(@"capture.snapshot", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSArray *identities = CaptureIdentities(input);
    if (!identities) return ShatterFail(error, @"conflict", @"The capture changed. Start again with the current picture.");
    NSMutableDictionary *snapshot = input.mutableCopy;
    snapshot[@"identities"] = identities;
    return snapshot;
  });
  ShatterRegister(@"capture.current", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return CaptureCurrent(input, error) ? @{} : nil;
  });
  ShatterRegister(@"net.send", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @try { return Send(input, error); }
    @catch (NSException *exception) { return ShatterFail(error, @"failed", @"Shatter could not build the HTTP request."); }
  });
  ShatterRegister(@"net.link-rewrite", RewriteLink);
  ShatterRegister(@"net.public-link", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *url = String(input[@"url"]) ?: @"";
    if (url.length > MaxLink) return ShatterFail(error, @"refused", @"The upload link is too long to keep.");
    NSString *decoded = url;
    for (NSUInteger pass = 0; ; pass++) {
      NSString *lower = decoded.lowercaseString;
      if ([lower containsString:@"{shatter-"] || [lower containsString:@"[redacted]"]) {
        return ShatterFail(error, @"refused", @"The host returned a link containing an uploader credential.");
      }
      if (![decoded containsString:@"%"]) break;
      NSString *next = decoded.stringByRemovingPercentEncoding;
      if (!next || [next isEqual:decoded]) break;
      if (pass == 3) return ShatterFail(error, @"refused", @"The upload link is encoded too many times.");
      decoded = next;
    }
    if (!SafeLine(url) || !AllowedURL([NSURL URLWithString:url])) return ShatterFail(error, @"failed", @"The host did not return a valid HTTP link.");
    return @{@"valid": @YES};
  });
  ShatterRegister(@"net.status", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *identifier = String(input[@"id"]);
    if (!Account(identifier)) return ShatterFail(error, @"usage", @"Give a valid transfer identifier.");
    [TransferLock lock];
    NSURLSessionTask *task = Transfers[identifier];
    NSProgress *pipe = Pipes[identifier];
    [TransferLock unlock];
    if (pipe.kind) return @{@"id":identifier, @"waiting":@YES, @"cancelled":@(pipe.cancelled)};
    if (pipe) return @{@"id":identifier, @"storage":pipe.userInfo[@"storage"] ?: @"sftp", @"total":@(pipe.totalUnitCount), @"cancelled":@(pipe.cancelled)};
    if (!task) return ShatterFail(error, @"not-found", @"No transfer is running with this ID.");
    return @{@"id": identifier, @"sent": @(task.countOfBytesSent), @"total": @(task.countOfBytesExpectedToSend),
      @"received": @(task.countOfBytesReceived)};
  });
  ShatterRegister(@"net.base64", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *value = String(input[@"text"]) ?: @"";
    return @{@"value": [[value dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0]};
  });
  ShatterRegister(@"net.cancel", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *identifier = String(input[@"id"]);
    if (!Account(identifier)) return ShatterFail(error, @"usage", @"Give a valid transfer identifier.");
    [TransferLock lock];
    id task = Transfers[identifier] ?: (id)Pipes[identifier];
    [TransferLock unlock];
    [task cancel];
    return @{@"changed": (task ? @YES : @NO)};
  });
  ShatterRegister(@"secret.import", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @try { return ImportUploader(input, error); }
    @catch (NSException *exception) { return ShatterFail(error, @"failed", @"Shatter could not read the uploader safely."); }
  });
  ShatterRegister(@"secret.link", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @try { return SealLink(input, error); }
    @catch (NSException *exception) { return ShatterFail(error, @"failed", @"Shatter could not protect the deletion link."); }
  });
  ShatterRegister(@"secret.remove-many", RemoveAccounts);
  ShatterRegister(@"net.regex", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @try { return Extract(input, error); }
    @catch (NSException *exception) { return ShatterFail(error, @"usage", @"The response expression is invalid."); }
  });
  for (NSString *mode in @[@"has", @"set", @"remove"]) {
    ShatterRegister([@"secret." stringByAppendingString:mode], ^NSDictionary *(NSDictionary *input, ShatterError error) {
      return SecretOp(input, error, mode);
    });
  }
}
