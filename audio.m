#import <AVFAudio/AVFAudio.h>
#import "bridge.h"

// AVAudioEngine can throw an Objective-C exception when the default input
// disappears between the format check and tap installation. Keep that boundary
// on the Objective-C side, including cleanup of a partially started device.
void stopInput(AVAudioEngine *engine) {
    @try { [engine.inputNode removeTapOnBus:0]; }
    @catch (NSException *exception) {}
    @try { [engine stop]; }
    @catch (NSException *exception) {}
}

int startInput(AVAudioEngine *engine, void (^receive)(const float *, int, int)) {
    @try {
        AVAudioInputNode *input = engine.inputNode;
        AVAudioFormat *format = [input outputFormatForBus:0];
        if (!input || !(format.sampleRate > 0) || !format.channelCount ||
            format.commonFormat != AVAudioPCMFormatFloat32) return 0;
        [input installTapOnBus:0 bufferSize:(AVAudioFrameCount)(format.sampleRate / 20) format:nil
                         block:^(AVAudioPCMBuffer *buffer, AVAudioTime *time) {
            if (!buffer.frameLength || !buffer.floatChannelData || !buffer.floatChannelData[0]) return;
            int rate = (int)buffer.format.sampleRate;
            if (buffer.stride == 1) {
                receive(buffer.floatChannelData[0], (int)buffer.frameLength, rate);
            } else {
                // For interleaved input take channel zero, not alternating channels.
                float *mono = malloc(sizeof(float) * buffer.frameLength);
                if (!mono) return;
                for (AVAudioFrameCount i=0; i<buffer.frameLength; ++i)
                    mono[i] = buffer.floatChannelData[0][i * buffer.stride];
                receive(mono, (int)buffer.frameLength, rate);
                free(mono);
            }
        }];
        if ([engine startAndReturnError:nil]) return 1;
    } @catch (NSException *exception) {}
    stopInput(engine);
    return 0;
}
