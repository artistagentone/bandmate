#import "AgentOneBridge.h"
#import "AgentOneGate.h"
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

static const size_t kMaxRequest = 64 * 1024;

static void Reply(int fd, int status, NSDictionary* body) {
    NSData* json = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    NSString* head = [NSString stringWithFormat:@"HTTP/1.1 %d %@\r\nContent-Type: application/json\r\n"
        "Content-Length: %lu\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
        status, status == 200 ? @"OK" : @"Refused", (unsigned long)json.length];
    NSMutableData* out = [[head dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [out appendData:json];
    send(fd, out.bytes, out.length, 0);
}

static void Serve(int fd, uint16_t port, NSString* version, void (^handler)(NSString*, NSDictionary*)) {
    NSMutableData* data = [NSMutableData data];
    NSData* end = [@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
    NSString* method = nil; NSString* path = nil;
    NSMutableDictionary<NSString*, NSString*>* headers = [NSMutableDictionary dictionary];
    NSUInteger bodyStart = 0, length = 0;
    char buffer[4096];
    while (data.length < kMaxRequest) {
        ssize_t n = recv(fd, buffer, sizeof buffer, 0);
        if (n <= 0) return;
        [data appendBytes:buffer length:(NSUInteger)n];
        if (!method) {
            NSRange r = [data rangeOfData:end options:0 range:NSMakeRange(0, data.length)];
            if (r.location == NSNotFound) continue;
            bodyStart = NSMaxRange(r);
            NSString* head = [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(0, r.location)]
                                                   encoding:NSUTF8StringEncoding];
            NSArray<NSString*>* lines = [head componentsSeparatedByString:@"\r\n"];
            NSArray<NSString*>* first = [lines.firstObject componentsSeparatedByString:@" "];
            if (first.count != 3) return;
            method = first[0]; path = first[1];
            for (NSString* line in [lines subarrayWithRange:NSMakeRange(1, lines.count - 1)]) {
                NSRange colon = [line rangeOfString:@":"];
                if (colon.location == NSNotFound) continue;
                headers[[line substringToIndex:colon.location].lowercaseString] =
                    [[line substringFromIndex:NSMaxRange(colon)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            }
            long long declared = headers[@"content-length"].longLongValue;
            if (declared < 0 || declared > (long long)kMaxRequest) return;
            length = (NSUInteger)declared;
        }
        if (data.length - bodyStart >= length) break;
    }
    if (!method || data.length - bodyStart < length) return;

    // A web page always sends Origin on a POST and cannot forge Host, so neither can drive Bandmate.
    NSString* host = headers[@"host"];
    if (headers[@"origin"] || !([host isEqual:[NSString stringWithFormat:@"127.0.0.1:%d", port]] ||
                                 [host isEqual:[NSString stringWithFormat:@"localhost:%d", port]])) {
        return Reply(fd, 403, @{@"error": @"forbidden"});
    }
    if ([method isEqual:@"GET"] && [path isEqual:@"/v1/handshake"]) {
        return Reply(fd, 200, @{@"app": @"bandmate", @"protocolVersion": @"1.0.0", @"version": version,
                                @"unlocked": @(AgentOneUnlocked())});
    }
    if (![method isEqual:@"POST"] || ![headers[@"content-type"] hasPrefix:@"application/json"]) {
        return Reply(fd, 404, @{@"error": @"not_found"});
    }
    NSDictionary* body = [NSJSONSerialization JSONObjectWithData:[data subdataWithRange:NSMakeRange(bodyStart, length)]
                                                         options:0 error:nil];
    if (![body isKindOfClass:[NSDictionary class]]) return Reply(fd, 400, @{@"error": @"bad_json"});
    if ([path isEqual:@"/v1/session"]) {
        BOOL ok = AgentOneStorePass(body[@"pass"]);
        return Reply(fd, ok ? 200 : 403, @{@"unlocked": @(AgentOneUnlocked())});
    }
    if ([path isEqual:@"/v1/message"]) {
        NSString* type = body[@"type"];
        if (![type isKindOfClass:[NSString class]]) return Reply(fd, 400, @{@"error": @"no_type"});
        if (!AgentOneUnlocked()) return Reply(fd, 403, @{@"error": @"locked"});
        dispatch_async(dispatch_get_main_queue(), ^{ handler(type, body); });
        return Reply(fd, 200, @{@"ok": @YES});
    }
    Reply(fd, 404, @{@"error": @"not_found"});
}

BOOL AgentOneBridgeStart(uint16_t port, NSString* version, void (^handler)(NSString*, NSDictionary*)) {
    int server = socket(AF_INET, SOCK_STREAM, 0);
    if (server < 0) return NO;
    int yes = 1;
    setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    struct sockaddr_in address = {};
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (bind(server, (struct sockaddr*)&address, sizeof address) != 0 || listen(server, 8) != 0) {
        close(server);
        return NO;
    }
    dispatch_async(dispatch_queue_create("one.artistagent.bandmate.bridge", DISPATCH_QUEUE_SERIAL), ^{
        for (;;) @autoreleasepool {
            int fd = accept(server, NULL, NULL);
            if (fd < 0) continue;
            struct timeval limit = {2, 0};
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit);
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
            Serve(fd, port, version, handler);
            close(fd);
        }
    });
    return YES;
}
