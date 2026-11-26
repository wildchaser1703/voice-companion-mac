#include "VoiceWhisperBridge.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <whisper.h>

struct VCWhisperContext {
    struct whisper_context *context;
};

static char *vc_copy_string(const char *message) {
    if (message == NULL) {
        return NULL;
    }

    const size_t length = strlen(message);
    char *copy = (char *) malloc(length + 1);
    if (copy != NULL) {
        memcpy(copy, message, length + 1);
    }
    return copy;
}

static void vc_set_error(char **error_message, const char *message) {
    if (error_message != NULL) {
        *error_message = vc_copy_string(message);
    }
}

VCWhisperContext *vc_whisper_create(const char *model_path, char **error_message) {
    if (error_message != NULL) {
        *error_message = NULL;
    }

    if (model_path == NULL || model_path[0] == '\0') {
        vc_set_error(error_message, "No Whisper model path was supplied.");
        return NULL;
    }

    struct whisper_context_params parameters = whisper_context_default_params();
    parameters.use_gpu = true;
    parameters.flash_attn = true;

    struct whisper_context *whisper_context = whisper_init_from_file_with_params(model_path, parameters);
    if (whisper_context == NULL) {
        vc_set_error(error_message, "Whisper could not load the selected model.");
        return NULL;
    }

    VCWhisperContext *bridge_context = (VCWhisperContext *) calloc(1, sizeof(VCWhisperContext));
    if (bridge_context == NULL) {
        whisper_free(whisper_context);
        vc_set_error(error_message, "Not enough memory to create a Whisper context.");
        return NULL;
    }

    bridge_context->context = whisper_context;
    return bridge_context;
}

void vc_whisper_destroy(VCWhisperContext *context) {
    if (context == NULL) {
        return;
    }

    if (context->context != NULL) {
        whisper_free(context->context);
    }
    free(context);
}

char *vc_whisper_transcribe(
    VCWhisperContext *context,
    const float *samples,
    int32_t sample_count,
    const char *language,
    int32_t thread_count,
    char **error_message
) {
    if (error_message != NULL) {
        *error_message = NULL;
    }

    if (context == NULL || context->context == NULL) {
        vc_set_error(error_message, "Whisper has not been initialized.");
        return NULL;
    }

    if (samples == NULL || sample_count <= 0) {
        vc_set_error(error_message, "No microphone audio was captured.");
        return NULL;
    }

    struct whisper_full_params parameters = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    parameters.print_realtime = false;
    parameters.print_progress = false;
    parameters.print_timestamps = false;
    parameters.print_special = false;
    parameters.translate = false;
    parameters.language = (language != NULL && language[0] != '\0') ? language : "en";
    parameters.detect_language = false;
    parameters.n_threads = thread_count > 0 ? thread_count : 4;
    parameters.offset_ms = 0;
    parameters.no_context = true;
    parameters.no_timestamps = true;
    parameters.single_segment = false;
    parameters.suppress_blank = true;
    parameters.suppress_nst = true;

    whisper_reset_timings(context->context);
    if (whisper_full(context->context, parameters, samples, sample_count) != 0) {
        vc_set_error(error_message, "Whisper could not transcribe the recorded audio.");
        return NULL;
    }

    size_t output_length = 0;
    const int segment_count = whisper_full_n_segments(context->context);
    for (int index = 0; index < segment_count; ++index) {
        const char *segment = whisper_full_get_segment_text(context->context, index);
        if (segment != NULL) {
            output_length += strlen(segment);
        }
    }

    char *output = (char *) calloc(output_length + 1, sizeof(char));
    if (output == NULL) {
        vc_set_error(error_message, "Not enough memory to assemble the transcript.");
        return NULL;
    }

    for (int index = 0; index < segment_count; ++index) {
        const char *segment = whisper_full_get_segment_text(context->context, index);
        if (segment != NULL) {
            strcat(output, segment);
        }
    }

    return output;
}

void vc_whisper_free_string(char *string) {
    free(string);
}
