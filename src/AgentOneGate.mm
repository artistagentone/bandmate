#import "AgentOneGate.h"
#import <Security/Security.h>

// The production public key (Agent One app/server/entitlements/trust-root.ts). Public by design.
#ifndef AGENT_ONE_KEY_X
#define AGENT_ONE_KID "prod-p384-2026-12"
#define AGENT_ONE_KEY_X "HlH71_YP3EY3HHlQfSPaJgiZf-6NgPftzEaV-DycgaTbfTgd5cobCx33GTZqqXi0"
#define AGENT_ONE_KEY_Y "CefzTxfzmXxfC3-cAS0uiqQvLL4Gy6uNeASLvTRWyrL7J74aoCF1JgsryMPE4Ug0"
#endif

static NSString* const kPassKey = @"agentOnePass";

static NSData* FromBase64Url(NSString* text) {
    NSMutableString* s = [text mutableCopy];
    [s replaceOccurrencesOfString:@"-" withString:@"+" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"_" withString:@"/" options:0 range:NSMakeRange(0, s.length)];
    while (s.length % 4) [s appendString:@"="];
    return [[NSData alloc] initWithBase64EncodedString:s options:0];
}

/// r||s (as JWS carries it) to the DER form Security.framework verifies.
static NSData* DerSignature(NSData* raw) {
    NSMutableData* body = [NSMutableData data];
    for (int half = 0; half < 2; half++) {
        const uint8_t* p = (const uint8_t*)raw.bytes + half * 48;
        NSUInteger n = 48;
        while (n > 1 && *p == 0) { p++; n--; }
        uint8_t pad = (p[0] & 0x80) ? 1 : 0, head[3] = {0x02, (uint8_t)(n + pad), 0};
        [body appendBytes:head length:2 + pad];
        [body appendBytes:p length:n];
    }
    NSMutableData* der = [NSMutableData dataWithBytes:"\x30" length:1];
    uint8_t len[2] = {0x81, (uint8_t)body.length};
    if (body.length < 128) [der appendBytes:len + 1 length:1];
    else [der appendBytes:len length:2];
    [der appendData:body];
    return der;
}

static NSDate* ParseDate(id value) {
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSISO8601DateFormatter* f = [[NSISO8601DateFormatter alloc] init];
    f.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSDate* date = [f dateFromString:value];
    if (date) return date;
    f.formatOptions = NSISO8601DateFormatWithInternetDateTime;
    return [f dateFromString:value];
}

BOOL AgentOnePassUnlocks(NSString* pass, NSDate* now) {
    if (![pass isKindOfClass:[NSString class]] || pass.length > 16000) return NO;
    NSArray<NSString*>* parts = [pass componentsSeparatedByString:@"."];
    if (parts.count != 3 || ![parts[0] isEqualToString:@"a1ent1"]) return NO;
    NSData* signature = FromBase64Url(parts[2]);
    NSData* payload = FromBase64Url(parts[1]);
    if (signature.length != 96 || !payload) return NO;

    NSMutableData* point = [NSMutableData dataWithBytes:"\x04" length:1];
    [point appendData:FromBase64Url(@AGENT_ONE_KEY_X)];
    [point appendData:FromBase64Url(@AGENT_ONE_KEY_Y)];
    NSDictionary* attributes = @{
        (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom,
        (id)kSecAttrKeyClass: (id)kSecAttrKeyClassPublic,
        (id)kSecAttrKeySizeInBits: @384,
    };
    SecKeyRef key = SecKeyCreateWithData((__bridge CFDataRef)point, (__bridge CFDictionaryRef)attributes, NULL);
    if (!key) return NO;
    BOOL genuine = SecKeyVerifySignature(key, kSecKeyAlgorithmECDSASignatureMessageX962SHA384,
        (__bridge CFDataRef)[parts[1] dataUsingEncoding:NSUTF8StringEncoding],
        (__bridge CFDataRef)DerSignature(signature), NULL);
    CFRelease(key);
    if (!genuine) return NO;

    NSDictionary* c = [NSJSONSerialization JSONObjectWithData:payload options:0 error:nil];
    if (![c isKindOfClass:[NSDictionary class]]) return NO;
    if (![c[@"typ"] isEqual:@"entitlement"] || ![c[@"alg"] isEqual:@"ES384"] || ![c[@"kid"] isEqual:@AGENT_ONE_KID]) return NO;
    if (![c[@"iss"] isEqual:@"https://accounts.artistagent.one"] || ![c[@"aud"] isEqual:@"agent-one-desktop"]) return NO;
    NSDate* issued = ParseDate(c[@"issuedAt"]);
    NSDate* grace = ParseDate(c[@"graceUntil"]);
    if (!issued || !grace || [issued timeIntervalSinceDate:now] > 900 || [now compare:grace] != NSOrderedAscending) return NO;
    return [c[@"capabilities"] isKindOfClass:[NSArray class]] && [c[@"capabilities"] containsObject:@"bandmate.studio"];
}

BOOL AgentOneStorePass(NSString* pass) {
    if (!AgentOnePassUnlocks(pass, [NSDate date])) return NO;
    [[NSUserDefaults standardUserDefaults] setObject:pass forKey:kPassKey];
    return YES;
}

BOOL AgentOneUnlocked(void) {
    return AgentOnePassUnlocks([[NSUserDefaults standardUserDefaults] stringForKey:kPassKey], [NSDate date]);
}
