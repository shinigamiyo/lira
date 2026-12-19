int prepare(const char *,const char *,const char *,const char *,int);
char *decodeAudio(const float *,int,int);
int bindMic(int);
#ifdef __OBJC__
@class AVAudioEngine;
int startInput(AVAudioEngine *engine, void (^receive)(const float *, int, int));
void stopInput(AVAudioEngine *engine);
#endif
