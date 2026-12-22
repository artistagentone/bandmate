#!/usr/bin/env python3
"""Turns Google's Hello A2A at the pinned commit into Bandmate. Every edit must match exactly once."""
import pathlib
import shutil
import sys

here = pathlib.Path(__file__).resolve().parent
upstream = pathlib.Path(sys.argv[1]).resolve()
app = upstream / "examples/hello_a2a"


def edit(path, old, new, count=1):
    text = path.read_text()
    found = text.count(old)
    if found != count:
        sys.exit(f"{path.name}: expected {count} of {old!r}, found {found}")
    path.write_text(text.replace(old, new))


for source in (here / "src").iterdir():
    shutil.copy(source, app / source.name)
(app / "agentone-ui").mkdir(exist_ok=True)
shutil.copy(here / "ui/index.html", app / "agentone-ui/index.html")

cmake = app / "CMakeLists.txt"
edit(cmake, "    HelloA2aLiveStyle.cc\n    calibration/sweep_generator.cc",
     "    HelloA2aLiveStyle.cc\n    AgentOneGate.mm\n    AgentOneBridge.mm\n    calibration/sweep_generator.cc")
edit(cmake, '    "-framework CoreMIDI"\n', '    "-framework CoreMIDI"\n    "-framework Security"\n')
edit(cmake, '"${CMAKE_CURRENT_SOURCE_DIR}/ui/dist"\n', '"${CMAKE_CURRENT_SOURCE_DIR}/agentone-ui"\n')
edit(cmake, '"MRT3 - Hello A2A"', '"Bandmate"')
edit(cmake, "$ENV{HOME}/Applications/MRT3 - Hello A2A.app", "$ENV{HOME}/Applications/Bandmate.app", 3)
edit(cmake, "com.google.mrt3.hello_a2a", "one.artistagent.bandmate", 2)

plist = app / "HelloA2aInfo.plist.in"
edit(plist, "com.google.mrt3.hello_a2a", "one.artistagent.bandmate")
edit(plist, "<string>MRT3 - Hello A2A</string>", "<string>Bandmate</string>")
edit(plist, "Hello A2A needs microphone access", "Bandmate needs microphone access")

controller = app / "HelloA2aController.mm"
edit(controller, "@implementation HelloA2aController {", """#import "AgentOneBridge.h"
#import "AgentOneGate.h"

static NSString* const kLockedMessage = @"Open Agent One with the Bandmate add-on active, then press play.";

@implementation HelloA2aController {""")
# Our builds are updated by Agent One, never pointed at Google's app.
edit(controller, """    [MagentaUpdateChecker checkWithCompletion:^(NSDictionary* update) {
        if (update) [weakSelf sendStateUpdate:@{@"update": update}];
    }];
""", """    static dispatch_once_t bridge;
    dispatch_once(&bridge, ^{
        // Controls only: nothing that opens a file panel or writes a file on request.
        NSSet* allowed = [NSSet setWithArray:@[@"param", @"resetGenerationParams", @"textPrompt", @"clearPrompt",
            @"toggleRole", @"setRoles", @"toggleAutoRole", @"setMirror", @"setCoarseStyle", @"setFineStyle",
            @"toggleStyleLink", @"selectPreset", @"savePreset", @"renamePreset", @"deletePreset", @"togglePlay",
            @"resetModel", @"setInputDevice", @"setOutputDevice"]];
        AgentOneBridgeStart(18950, @"1.0.0", ^(NSString* type, NSDictionary* body) {
            if ([allowed containsObject:type]) [weakSelf handleScriptMessage:type body:body];
        });
    });
""")
edit(controller, "- (void)setPlaying:(BOOL)playing {\n", """- (void)setPlaying:(BOOL)playing {
    if (playing && !AgentOneUnlocked()) {
        [self reportError:kLockedMessage kind:@"audioDevice"];
        playing = NO;
    }
""")
edit(controller, "demo:(NSInteger)demo playing:(BOOL)playing {\n", """demo:(NSInteger)demo playing:(BOOL)playing {
    playing = playing && AgentOneUnlocked();
""")
print("applied")
