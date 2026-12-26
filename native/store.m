#import "store.h"

static NSDictionary *Fail(NSError **error, NSString *code, NSString *message) {
  if (error) *error = ShatterRefusal(code, message);
  return nil;
}

static BOOL Plain(NSString *text) {
  return [text isKindOfClass:NSString.class] && text.length <= 2048 &&
    [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound &&
    ![text containsString:@"{shatter-"] && ![text containsString:@"\\"];
}

static BOOL Link(NSString *text) {
  NSArray *parts = [text componentsSeparatedByString:@"{key}"];
  if (parts.count != 2 || ![[parts.firstObject componentsSeparatedByString:@"://"].lastObject containsString:@"/"]) return NO;
  NSString *example = [text stringByReplacingOccurrencesOfString:@"{key}" withString:@"object"];
  NSURLComponents *url = [NSURLComponents componentsWithString:example];
  return !url.user && !url.password && !url.query && !url.fragment && url.host.length &&
    ([url.scheme isEqual:@"https"] || ([url.scheme isEqual:@"http"] && [url.host isEqual:@"127.0.0.1"])) &&
    [url.path containsString:@"object"] && [NSURL URLWithString:example encodingInvalidCharacters:NO] != nil;
}

NSDictionary *ShatterStoreProfile(NSDictionary *source, NSDictionary *input, NSError **error) {
  NSString *kind = source[@"Storage"];
  BOOL sftp = [kind isEqual:@"sftp"];
  if (!sftp && ![kind isEqual:@"folder"]) return Fail(error, @"usage", @"Choose folder or sftp storage.");
  NSMutableDictionary *profile = [NSMutableDictionary dictionary];
  for (NSString *key in @[@"Storage", @"Endpoint", @"Folder", @"Link", @"Host"]) {
    if (!source[key]) continue;
    if (!Plain(source[key])) return Fail(error, @"usage", @"Use plain storage settings without control characters or Keychain references.");
    profile[key] = source[key];
  }
  NSString *base = profile[@"Endpoint"];
  if (!base.isAbsolutePath || [base.pathComponents containsObject:@".."] || [base.pathComponents containsObject:@"."]) {
    return Fail(error, @"usage", @"Give an absolute destination folder in Endpoint.");
  }
  if (profile[@"Link"] && !Link(profile[@"Link"])) return Fail(error, @"usage", @"Use an HTTPS Link with {key} in its path and no credentials or query.");
  if (sftp) {
    NSString *host = profile[@"Host"];
    NSString *pattern = @"^([A-Za-z0-9_][A-Za-z0-9_.-]*@)?[A-Za-z0-9][A-Za-z0-9_.-]*$";
    NSNumber *port = source[@"Port"] ?: @22;
    if (!host.length || host.length > 253 || [host rangeOfString:pattern options:NSRegularExpressionSearch].location == NSNotFound ||
        ![port isKindOfClass:NSNumber.class] || port.integerValue < 1 || port.integerValue > 65535 || port.doubleValue != port.integerValue) {
      return Fail(error, @"usage", @"Give an SFTP Host such as user@server and a valid Port.");
    }
    profile[@"Port"] = port;
  }
  profile[@"StoreID"] = NSUUID.UUID.UUIDString;
  return @{@"spec":profile};
}

void ShatterOpenStore(void) {
  ShatterRegister(@"secret.store-trash", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *path = input[@"path"];
    if (!Plain(path) || !path.isAbsolutePath || ![NSFileManager.defaultManager trashItemAtURL:[NSURL fileURLWithPath:path] resultingItemURL:nil error:nil]) {
      return Fail(error, @"failed", @"Shatter could not move the shared file to Trash.");
    }
    return @{@"changed":@YES};
  });
}
