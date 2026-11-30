// Dia Agent Logger — a DiaTweaks local tweak, for research only.
// Records the messages between Dia and its chat helper to ~/Desktop/dia-agent-frames.jsonl,
// so a tweak that answers Dia's chat itself can speak the same format. Changes nothing.
// The log contains your chat prompts and page content: delete it when you're done.

#import "StdPatch/StdPatch.h"
#import "Patches/AgentTransport/AgentRelay.h"

extern DPPatch DPDiaAgentLogger;

static const NSUInteger DPLogMaxFrame = 4000;

static void DPLogFrame(NSString *direction, NSData *line) {
    static dispatch_queue_t queue;
    static NSFileHandle *file;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("dp.agentlogger", DISPATCH_QUEUE_SERIAL);
        NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Desktop/dia-agent-frames.jsonl"];
        if (![NSFileManager.defaultManager fileExistsAtPath:path]) [NSFileManager.defaultManager createFileAtPath:path contents:nil attributes:nil];
        file = [NSFileHandle fileHandleForWritingAtPath:path];
        [file seekToEndOfFile];
    });
    NSData *copy = [line subdataWithRange:NSMakeRange(0, MIN(line.length, DPLogMaxFrame))];
    dispatch_async(queue, ^{
        NSString *text = [[NSString alloc] initWithData:copy encoding:NSUTF8StringEncoding] ?: @"<not UTF-8>";
        NSDictionary *entry = @{ @"dir" : direction, @"bytes" : @(line.length), @"frame" : text };
        NSData *json = [NSJSONSerialization dataWithJSONObject:entry options:0 error:nil];
        if (!json) return;
        [file writeData:json];
        [file writeData:[NSData dataWithBytes:"\n" length:1]];
    });
}

static void DPApplyDiaAgentLogger(DPPatch *patch) {
    if (!patch->on) return DPSetAgentFilters(patch->key, nil, nil);
    DPSetAgentFilters(patch->key,
        ^NSData *(NSData *line, DPAgentReply reply) { DPLogFrame(@"dia->agent", line); return line; },
        ^NSData *(NSData *line, DPAgentReply reply) { DPLogFrame(@"agent->dia", line); return line; });
}

// DiaTweaks doesn't call apply at launch; filters must be set before Dia starts its chat helper.
static void DPInstallDiaAgentLogger(void) { DPApplyDiaAgentLogger(&DPDiaAgentLogger); }

DP_PATCH(DPDiaAgentLogger) {
    .key = @"diaAgentLogger",
    .defaultOn = NO,
    .title = @"Dia Agent Logger",
    .detail = @"Research only: records Dia’s chat traffic to dia-agent-frames.jsonl on your Desktop. Relaunch Dia after turning it on.",
    .symbol = @"doc.text.magnifyingglass",
    .tint = @"systemPurpleColor",
    .order = 263,
    .section = @"AI",
    .install = DPInstallDiaAgentLogger,
    .apply = DPApplyDiaAgentLogger,
};
