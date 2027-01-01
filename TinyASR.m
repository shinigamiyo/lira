// Accessed only from inferenceQueue. No microphone or filesystem writes.
#import <AVFAudio/AVFAudio.h>
#import <Foundation/Foundation.h>
#include <zlib.h>
#include "tinyasr.h"

static tinyasr_models *model;

static NSData *unpack(const char *path, size_t expected) {
    if (!path) return nil;
    gzFile input = gzopen(path,"rb");
    if (!input) return nil;
    NSMutableData *data = [NSMutableData dataWithLength:expected];
    int count = gzread(input,data.mutableBytes,(unsigned)expected);
    BOOL ok = count == expected && gzgetc(input) == -1 && gzeof(input);
    return gzclose(input)==Z_OK && ok ? data : nil;
}

void releaseTiny(void) {
    if (model) tinyasr_free(model);
    model = NULL;
}

int prepareTiny(const char *asr, const char *vad) {
    @autoreleasepool {
        NSData *a = unpack(asr,38257705), *v = unpack(vad,2204103);
        if (!a || !v) return 0;
        char err[256] = {0};
        tinyasr_models *next = tinyasr_load(a.bytes,a.length,v.bytes,v.length,err,sizeof err);
        if (!next) return 0;
        tinyasr_set_threads(next,2);
        tinyasr_file *probe = tinyasr_file_new(next,"ru",4,err,sizeof err);
        if (!probe) { tinyasr_free(next); return 0; }
        tinyasr_file_free(probe);
        releaseTiny();
        model = next;
        return 1;
    }
}

static AVAudioPCMBuffer *resample(const float *pcm, int n, int rate) {
    AVAudioFormat *src = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:1];
    AVAudioFormat *dest = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:16000 channels:1];
    if (!src || !dest) return nil;
    AVAudioConverter *converter = [[AVAudioConverter alloc] initFromFormat:src toFormat:dest];
    if (!converter) return nil;
    AVAudioPCMBuffer *in = [[AVAudioPCMBuffer alloc] initWithPCMFormat:src frameCapacity:n];
    AVAudioPCMBuffer *out = [[AVAudioPCMBuffer alloc] initWithPCMFormat:dest frameCapacity:ceil(n*16000.0/rate)+256];
    if (!in || !out) return nil;
    memcpy(in.floatChannelData[0],pcm,n*sizeof(float));
    in.frameLength=n;
    __block BOOL sent=NO;
    AVAudioConverterOutputStatus result=[converter convertToBuffer:out error:NULL withInputFromBlock:
      ^AVAudioBuffer *(AVAudioPacketCount amount, AVAudioConverterInputStatus *status) {
        if (sent) { *status=AVAudioConverterInputStatus_EndOfStream; return nil; }
        sent=YES; *status=AVAudioConverterInputStatus_HaveData; return in;
    }];
    return result==AVAudioConverterOutputStatus_Error || !out.frameLength ? nil : out;
}

char *decodeTiny(const float *samples,int n,int rate) {
    @autoreleasepool {
        if (!model || !samples || n<=0 || rate<=0) return NULL;
        AVAudioPCMBuffer *buffer=nil;
        if (rate!=16000) {
            buffer=resample(samples,n,rate);
            if (!buffer) return NULL;
        }
        char err[256]={0};
        tinyasr_file *file=tinyasr_file_new(model,"ru",4,err,sizeof err);
        if (!file) return NULL;
        if (buffer) tinyasr_file_push(file,buffer.floatChannelData[0],buffer.frameLength);
        else tinyasr_file_push(file,samples,n);
        tinyasr_file_finish(file);
        NSMutableArray *words=[NSMutableArray array];
        const char *json;
        while ((json=tinyasr_file_next(file))) {
            NSData *data=[NSData dataWithBytes:json length:strlen(json)];
            NSArray *items=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            if (![items isKindOfClass:NSArray.class]) {tinyasr_file_free(file);return NULL;}
            for (NSDictionary *item in items) {
                NSString *word=item[@"text"];
                if (word.length) [words addObject:word];
            }
        }
        tinyasr_file_free(file);
        return strdup([words componentsJoinedByString:@" "].UTF8String);
    }
}
