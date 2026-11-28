// Punte JNI minimală către whisper.cpp: încarcă un model, transcrie o felie de audio, citește segmentele.
// Scrisă pentru MINDSTORM; folosește doar API-ul public din whisper.h.
#include <jni.h>
#include <stdlib.h>
#include <string.h>
#include "whisper.h"

#define FN(name) Java_tf_trom_mindstorm_WhisperLib_##name

JNIEXPORT jlong JNICALL FN(initModel)(JNIEnv *env, jclass cls, jstring path) {
    (void) cls;
    const char *p = (*env)->GetStringUTFChars(env, path, NULL);
    struct whisper_context_params cp = whisper_context_default_params();
    cp.use_gpu = false;
    cp.flash_attn = true;
    struct whisper_context *ctx = whisper_init_from_file_with_params(p, cp);
    (*env)->ReleaseStringUTFChars(env, path, p);
    return (jlong) ctx;
}

JNIEXPORT void JNICALL FN(freeModel)(JNIEnv *env, jclass cls, jlong ctx) {
    (void) env;
    (void) cls;
    if (ctx != 0) whisper_free((struct whisper_context *) ctx);
}

/** Întoarce numărul de segmente, sau -1 la eroare. */
JNIEXPORT jint JNICALL FN(transcribe)(JNIEnv *env, jclass cls, jlong ctx, jint threads, jstring lang, jfloatArray audio, jint mode) {
    (void) cls;
    struct whisper_context *c = (struct whisper_context *) ctx;
    if (c == NULL) return -1;
    const char *l = (*env)->GetStringUTFChars(env, lang, NULL);
    jfloat *data = (*env)->GetFloatArrayElements(env, audio, NULL);
    const jsize n = (*env)->GetArrayLength(env, audio);

    struct whisper_full_params p = whisper_full_default_params(mode == 2 ? WHISPER_SAMPLING_BEAM_SEARCH : WHISPER_SAMPLING_GREEDY);
    p.print_realtime = false;
    p.print_progress = false;
    p.print_timestamps = false;
    p.print_special = false;
    p.translate = false;
    p.language = l;
    p.detect_language = false;
    p.n_threads = threads;
    p.no_context = true;
    p.single_segment = false;
    p.temperature_inc = 0.0f; // fără reîncercări cu temperatură: întârzie fără să ajute pe enunțuri scurte
    if (mode == 2) {
        // Calitate maximă: beam search cu 5 căi, reîncercări cu temperatură, context între ferestre.
        p.beam_search.beam_size = 5;
        p.temperature_inc = 0.2f;
        p.no_context = false;
    }
    if (mode == 1) {
        // Mod „enunț în direct": un singur segment, fără momente, iar encoderul vede doar cât durează
        // fraza (cadre de 20 ms), nu 30 s. Aproximativ de 2-3 ori mai repede.
        p.single_segment = true;
        p.no_timestamps = true;
        int frames = n / 320;
        int ctx = ((int) (frames * 1.25) + 128 + 63) / 64 * 64;
        if (ctx < 512) ctx = 512;
        if (ctx > 1500) ctx = 1500;
        p.audio_ctx = ctx;
    }

    int rc = whisper_full(c, p, data, n);
    (*env)->ReleaseFloatArrayElements(env, audio, data, JNI_ABORT);
    (*env)->ReleaseStringUTFChars(env, lang, l);
    return rc == 0 ? whisper_full_n_segments(c) : -1;
}

JNIEXPORT jstring JNICALL FN(segmentText)(JNIEnv *env, jclass cls, jlong ctx, jint i) {
    (void) cls;
    const char *t = whisper_full_get_segment_text((struct whisper_context *) ctx, i);
    return (*env)->NewStringUTF(env, t ? t : "");
}

/** Începutul segmentului, în sutimi de secundă. */
JNIEXPORT jlong JNICALL FN(segmentStart)(JNIEnv *env, jclass cls, jlong ctx, jint i) {
    (void) env;
    (void) cls;
    return (jlong) whisper_full_get_segment_t0((struct whisper_context *) ctx, i);
}

/** Sfârșitul segmentului, în sutimi de secundă. */
JNIEXPORT jlong JNICALL FN(segmentEnd)(JNIEnv *env, jclass cls, jlong ctx, jint i) {
    (void) env;
    (void) cls;
    return (jlong) whisper_full_get_segment_t1((struct whisper_context *) ctx, i);
}
