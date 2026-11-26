#ifndef VoiceWhisperBridge_h
#define VoiceWhisperBridge_h

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct VCWhisperContext VCWhisperContext;

/// Creates a reusable, local Whisper context. The caller owns the returned context.
VCWhisperContext *vc_whisper_create(const char *model_path, char **error_message);

/// Releases a context created by vc_whisper_create.
void vc_whisper_destroy(VCWhisperContext *context);

/// Transcribes mono 16 kHz Float32 PCM. The caller owns the returned UTF-8 string.
char *vc_whisper_transcribe(
    VCWhisperContext *context,
    const float *samples,
    int32_t sample_count,
    const char *language,
    int32_t thread_count,
    char **error_message
);

/// Releases a string returned through this API.
void vc_whisper_free_string(char *string);

#ifdef __cplusplus
}
#endif

#endif
