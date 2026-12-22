// The loopback connection Agent One uses to find Bandmate and drive its controls.
#import <Foundation/Foundation.h>

/// Listens on 127.0.0.1. `handler` receives each control message on the main queue.
BOOL AgentOneBridgeStart(uint16_t port, NSString* version, void (^handler)(NSString* type, NSDictionary* body));
