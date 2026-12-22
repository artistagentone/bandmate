#import "../src/AgentOneBridge.h"
#import "../src/AgentOneGate.h"
int main(int argc, char** argv) {
    @autoreleasepool {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"agentOnePass"];
        if (!AgentOneBridgeStart(18977, @"test", ^(NSString* type, NSDictionary* body) {
                printf("message %s\n", type.UTF8String); fflush(stdout); })) return 1;
        dispatch_main();
    }
}
