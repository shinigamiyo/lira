#include "api.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static const SherpaOnnxOfflineRecognizer *r;
extern int prepareTiny(const char *,const char *);
extern char *decodeTiny(const float *,int,int);
extern void releaseTiny(void);
static int tiny;
// The caller serializes model changes and decoding on inferenceQueue.
int prepare(const char *encoder, const char *decoder, const char *joiner,
            const char *tokens, int kind) {
 if(kind==3){
   if(!prepareTiny(encoder,decoder))return 0;
   if(r) SherpaOnnxDestroyOfflineRecognizer(r);
   r=NULL; tiny=1;
   return 1;
 }
 if(!encoder || !decoder || !tokens || (!kind && !joiner)) return 0;
 SherpaOnnxOfflineRecognizerConfig cfg={0};
 cfg.feat_config.sample_rate=16000;
 cfg.feat_config.feature_dim=(kind==1) ? 80 : 128;
 cfg.decoding_method="greedy_search";
 SherpaOnnxOfflineModelConfig *m=&cfg.model_config;
 m->num_threads=4;
 m->provider="cpu";
 if(kind){
   m->whisper.encoder=encoder;
   m->whisper.decoder=decoder;
   m->whisper.language="ru";
   m->whisper.task="transcribe";
 }else{
   m->transducer.encoder=encoder;
   m->transducer.decoder=decoder;
   m->transducer.joiner=joiner;
   m->model_type="nemo_transducer";
 }
 m->tokens=tokens;
 const SherpaOnnxOfflineRecognizer *next=SherpaOnnxCreateOfflineRecognizer(&cfg);
 if(!next) return 0;
 const SherpaOnnxOfflineRecognizer *old=r;
 if(tiny) releaseTiny();
 tiny=0; r=next;
 if(old) SherpaOnnxDestroyOfflineRecognizer(old);
 return 1;
}
char *decodeAudio(const float *samples,int n,int rate){
 if(tiny)return decodeTiny(samples,n,rate);
 if(!r || !samples || n<=0) return NULL;
 const SherpaOnnxOfflineStream *s=SherpaOnnxCreateOfflineStream(r);
 if(!s)return NULL;
 SherpaOnnxAcceptWaveformOffline(s,rate,samples,n);
 SherpaOnnxDecodeOfflineStream(r,s);
 const SherpaOnnxOfflineRecognizerResult *out=SherpaOnnxGetOfflineStreamResult(s);
 char *text=out&&out->text?strdup(out->text):NULL;
 if(out)SherpaOnnxDestroyOfflineRecognizerResult(out);
 SherpaOnnxDestroyOfflineStream(s);return text;
}
#ifdef TEST
#include <time.h>
int main(int argc,char **argv){
 if(argc!=6 || !prepare(argv[1],argv[2],argv[3],argv[4],atoi(argv[5])))return 1;
 const SherpaOnnxWave *w=SherpaOnnxReadWave("sample.wav");
 if(!w) return 1;
 for(int i=0;i<4;i++){
 double t=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e6;
 char *p=decodeAudio(w->samples,w->num_samples,w->sample_rate);
 printf("%.0f ms %s\n",clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e6-t,p?p:"");free(p);}
 SherpaOnnxFreeWave(w);
}
#endif
