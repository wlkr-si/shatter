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
  NSDictionary *reply = ShatterStorageHTTP(request, body, input[@"transfer"], seconds, input[@"upload_source"], error);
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

static NSDictionary *FTPCurl(NSDictionary *input, NSDictionary *values, NSArray *args, NSTimeInterval deadline, BOOL capped, ShatterError error);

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
  NSString *scheme = [spec[@"TLSMode"] isEqual:@"explicit"] ? @"ftp" : kind;
  NSString *base = [NSString stringWithFormat:@"%@://%@:%@/", scheme, host, spec[@"Port"]];
  NSMutableArray *args = [@[@"-q", @"--silent", @"--config", @"-", @"--proxy", @"", @"--globoff", @"--ftp-skip-pasv-ip",
    @"--max-filesize", list ? @"4194304" : @"134217728"] mutableCopy];
  if (!plain) {
    [args addObjectsFromArray:@[@"--ssl-reqd", @"--write-out", @"%{stderr}%{response_code} %{time_appconnect}"]];
    if ([host isEqual:@"127.0.0.1"] && input[@"ca"]) [args addObjectsFromArray:@[@"--cacert", input[@"ca"]]];
  }
  if (list) {
    if (![path hasSuffix:@"/"]) path = [path stringByAppendingString:@"/"];
    [args addObjectsFromArray:@[@"--request", @"MLSD"]];
  } else if (upload) {
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if (!file.isAbsolutePath || ![attrs.fileType isEqual:NSFileTypeRegular] || attrs.fileSize > 128*1024*1024) {
      return ShatterFail(error, @"refused", @"Choose a regular file up to 128 MB.");
    }
    [args addObjectsFromArray:@[@"--ftp-create-dirs", @"--upload-file", file]];
  } else if (![action isEqual:@"get"]) {
    [args addObject:@"--head"];
    if ([action isEqual:@"rename"] && [spec[@"NoOverwrite"] isEqual:@YES] && Plain(target) && ![target.pathComponents containsObject:@".."]) {
      [args addObjectsFromArray:@[@"--quote", [@"RNFR " stringByAppendingString:path], @"--quote", [NSString stringWithFormat:@"RNTO %@/%@", root, target]]];
    } else if ([action isEqual:@"mkdir"] || [action isEqual:@"delete"]) {
      NSString *verb = [action isEqual:@"mkdir"] ? @"MKD " : @"DELE ";
      [args addObjectsFromArray:@[@"--quote", [verb stringByAppendingString:path]]];
    } else return ShatterFail(error, @"refused", @"FTP rename needs a server that refuses replacement.");
    path = @"/";
  }
  [args addObjectsFromArray:@[@"--url", [base stringByAppendingString:EncodePath(path)]]];
  return FTPCurl(input, values, args, NSProcessInfo.processInfo.systemUptime + [input[@"timeout"] doubleValue], !plain, error);
}

static NSDictionary *FTPCurl(NSDictionary *input, NSDictionary *values, NSArray *args, NSTimeInterval deadline, BOOL capped, ShatterError error) {
  NSString *action = input[@"action"], *file = input[@"file"];
  BOOL upload = [action isEqual:@"put"], list = [action isEqual:@"list"];
  NSDictionary *spec = input[@"spec"];
  BOOL secure = [spec[@"Storage"] isEqual:@"ftps"], explicit = [spec[@"TLSMode"] isEqual:@"explicit"];
  NSTimeInterval remaining = deadline - NSProcessInfo.processInfo.systemUptime;
  if (remaining < 0.001) return ShatterFail(error, @"timeout", @"The FTP request timed out.");
  if (ShatterTransferCancelled(input[@"transfer"]) || ShatterFilmClientGone(input))
    return ShatterFail(error, @"refused", @"The FTP request was canceled.");
  NSMutableArray *options = [args mutableCopy];
  [options addObjectsFromArray:@[@"--max-time", [NSString stringWithFormat:@"%.3f",remaining]]];
  if (capped) [options addObjectsFromArray:@[@"--tls-max", @"1.2"]];
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/curl"];
  task.arguments = options;
  task.environment = @{};
  NSPipe *config = NSPipe.pipe, *output = NSPipe.pipe;
  task.standardInput = config;
  task.standardOutput = output;
  NSPipe *info = NSPipe.pipe;
  task.standardError = info;
  NSString *login = [NSString stringWithFormat:@"%@:%@", values[@"Username"], values[@"Password"]];
  NSData *data = Bytes([NSString stringWithFormat:@"user = \"%@\"\n", [login stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""]]);
  int lock = -1;
  if (!ShatterBeginCapturePublication(input[@"upload_source"], &lock, YES, error)) return nil;
  if (![task launchAndReturnError:nil]) {
    if (lock >= 0) close(lock);
    return ShatterFail(error, @"failed", @"Could not start system curl.");
  }
  BOOL wrote = [config.fileHandleForWriting writeData:data error:nil];
  [config.fileHandleForWriting closeFile];
  if (lock >= 0) close(lock);
  __block NSData *reply = nil;
  dispatch_semaphore_t ended = dispatch_semaphore_create(0);
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    reply = [output.fileHandleForReading readDataToEndOfFileAndReturnError:nil];
    dispatch_semaphore_signal(ended);
  });
  NSTimeInterval until = deadline + 2;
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
    if (secure) {
      NSString *metrics = [[NSString alloc] initWithData:[info.fileHandleForReading readDataToEndOfFile] encoding:NSASCIIStringEncoding];
      BOOL beforeLogin = [metrics hasSuffix:@" 0.000000"];
      if (status == 35 && capped && beforeLogin && (explicit ? [metrics hasPrefix:@"234 "] || [metrics hasPrefix:@"334 "] : [metrics hasPrefix:@"000 "]))
        return FTPCurl(input, values, args, deadline, NO, error);
      if (status == 60 || status == 77) return ShatterFail(error, @"permission", @"FTPS could not verify the server certificate.");
      if (status == 64 && explicit && beforeLogin) return ShatterFail(error, @"permission", @"The FTPS server refused AUTH. No login was sent.");
      if (status == 64) return ShatterFail(error, @"permission", @"The FTPS server refused PROT P for protected files.");
      if (status == 35 && beforeLogin) return ShatterFail(error, @"permission", @"The FTPS TLS handshake failed before login.");
      if (status == 35 || status == 13) return ShatterFail(error, @"permission", @"FTPS could not open a protected data connection.");
    }
    if (status == 78) return ShatterFail(error, @"not-found", @"The FTP file was not found.");
    if (status == 63) return ShatterFail(error, @"refused", @"The FTP result is too large.");
    if (status == 21) return ShatterFail(error, @"conflict", @"The FTP server refused the file change.");
    NSString *code = status == 28 ? @"timeout" : @"failed";
    if (upload && wrote && status != 6 && status != 7) return @{@"code":code, @"error":@"Check the FTP server before retrying.", @"unconfirmed":@YES};
    return ShatterFail(error, code, @"Check the FTP connection, folder and server permissions.");
  }
  if (list) {
    NSString *lines = [[NSString alloc] initWithData:reply encoding:NSUTF8StringEncoding];
    if (!lines || [lines containsString:values[@"Password"]] || [lines containsString:ShatterEncode(values[@"Password"])]) return ShatterFail(error, @"refused", @"Cannot display this FTP listing.");
    return @{@"listing":lines};
  }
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
@property(nonatomic) BOOL direct;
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
    self.failure = ShatterRefusal(@"refused", self.direct ? @"Choose a download of at most 32 MiB." : @"Choose a smaller remote folder or file.");
    [task cancel];
  } else [self.data appendData:data];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)failure {
  if (!self.failure && failure) self.failure = ShatterRefusal(failure.code == NSURLErrorTimedOut ? @"timeout" : @"failed",
      self.direct ? @"Could not download the file." : @"The storage request did not finish.");
  dispatch_semaphore_signal(self.done);
}
@end

static NSData *RemoteRead(NSURLRequest *request, NSUInteger limit, NSDictionary *storage, ShatterError error) {
  BOOL direct = !storage;
  NSTimeInterval seconds = direct ? 30 : [storage[@"timeout"] doubleValue];
  NSURLSessionConfiguration *config = ShatterSessionConfiguration(seconds);
  if (direct) config.HTTPShouldSetCookies = NO;
  ShatterRemoteRead *read = [ShatterRemoteRead new];
  read.direct = direct;
  read.data = NSMutableData.data;
  read.limit = limit;
  read.done = dispatch_semaphore_create(0);
  NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:read delegateQueue:nil];
  NSURLSessionDataTask *task = direct ? [session dataTaskWithURL:request.URL] : [session dataTaskWithRequest:request];
  [task resume];
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + seconds;
  dispatch_time_t wait = direct ? 31 * NSEC_PER_SEC : 50 * NSEC_PER_MSEC;
  while (dispatch_semaphore_wait(read.done, dispatch_time(DISPATCH_TIME_NOW, wait))) {
    BOOL stopped = !direct && ShatterFilmClientGone(storage);
    if (!direct && !stopped && NSProcessInfo.processInfo.systemUptime < until) continue;
    [session invalidateAndCancel];
    if (direct) return ShatterFail(error, @"timeout", @"The download timed out.");
    return ShatterFail(error, stopped ? @"refused" : @"timeout", stopped ? @"The storage request was canceled." : @"The server took too long to answer.");
  }
  [session finishTasksAndInvalidate];
  if (read.failure) {
    *error = read.failure;
    return nil;
  }
  NSInteger status = [(NSHTTPURLResponse *)task.response statusCode];
  if (direct) {
    if (status == 200 && read.data.length) return read.data;
    return ShatterFail(error, @"failed", @"Give a direct link to a nonempty file without redirects.");
  }
  if (status == 200 || status == 201 || status == 204 || (status == 207 && [request.HTTPMethod isEqual:@"PROPFIND"])) return read.data;
  NSString *code = status == 403 || status == 401 ? @"permission" : status == 404 ? @"not-found" :
    status == 412 || status == 409 || status == 405 ? @"conflict" : @"failed";
  return ShatterFail(error, code, [NSString stringWithFormat:@"Storage returned HTTP %ld.", (long)status]);
}

@interface ShatterXMLShape : NSObject <NSXMLParserDelegate>
@property(nonatomic) NSUInteger depth;
@property(nonatomic) NSUInteger count;
@property(nonatomic) BOOL refused;
@end

@implementation ShatterXMLShape
- (void)refuse:(NSXMLParser *)parser {
  self.refused = YES;
  [parser abortParsing];
}
- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)name namespaceURI:(NSString *)uri
 qualifiedName:(NSString *)qualified attributes:(NSDictionary<NSString *, NSString *> *)attributes {
  if (++self.depth > 128 || ++self.count > 500000) [self refuse:parser];
}
- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)name namespaceURI:(NSString *)uri qualifiedName:(NSString *)qualified {
  self.depth--;
}
- (void)parser:(NSXMLParser *)parser foundInternalEntityDeclarationWithName:(NSString *)name value:(NSString *)value {
  [self refuse:parser];
}
- (void)parser:(NSXMLParser *)parser foundExternalEntityDeclarationWithName:(NSString *)name publicID:(NSString *)publicID systemID:(NSString *)systemID {
  [self refuse:parser];
}
@end

NSXMLDocument *ShatterXML(NSString *text) {
  if ([text containsString:@"<!DOCTYPE"] || [text containsString:@"<!ENTITY"] || [text containsString:@"\0"]) return nil;
  NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
  if (!data) return nil;
  ShatterXMLShape *shape = [ShatterXMLShape new];
  NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
  parser.shouldResolveExternalEntities = NO;
  parser.delegate = shape;
  if (![parser parse] || shape.refused) return nil;
  NSXMLDocument *doc = [[NSXMLDocument alloc] initWithData:data options:NSXMLNodeLoadExternalEntitiesNever error:nil];
  return doc.DTD ? nil : doc;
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
  NSXMLDocument *doc = ShatterXML(xml);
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

static ShatterOp const Download = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSURL *url = [NSURL URLWithString:input[@"url"]];
  if (!url.host.length || url.user || url.password || !([url.scheme.lowercaseString isEqual:@"https"] ||
      ([url.scheme.lowercaseString isEqual:@"http"] && [url.host isEqual:@"127.0.0.1"]))) {
    return ShatterFail(error, @"usage", @"Give a direct HTTPS link without credentials.");
  }
  NSData *data = RemoteRead([NSURLRequest requestWithURL:url], 32 * 1024 * 1024, nil, error);
  if (!data) return nil;
  NSError *cause = nil;
  if (![data writeToFile:input[@"out"] options:NSDataWritingWithoutOverwriting error:&cause]) { *error = cause; return nil; }
  return @{@"bytes": @(data.length)};
};

void ShatterOpenStore(void) {
  ShatterRegister(@"file.download", Download);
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
