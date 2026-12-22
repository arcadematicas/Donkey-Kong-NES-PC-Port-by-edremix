#if defined(__ANDROID__)
#include <SDL.h>
#include <SDL_system.h>
#include <jni.h>
#include <string.h>

#include "launcher_files.h"

static int android_pick_rom(const char* title, const char* const* patterns,
                            int num_patterns, char* out_path, size_t out_cap) {
    (void)title;
    (void)patterns;
    (void)num_patterns;
    if (!out_path || out_cap == 0) return -1;
    out_path[0] = '\0';

    JNIEnv* env = SDL_AndroidGetJNIEnv();
    jobject activity = SDL_AndroidGetActivity();
    if (!env || !activity) return -1;

    jclass activity_class = (*env)->GetObjectClass(env, activity);
    if (!activity_class) return -1;
    jmethodID request = (*env)->GetMethodID(env, activity_class, "requestRomPicker", "()V");
    jmethodID poll = (*env)->GetMethodID(env, activity_class, "pollRomPickerResult", "()Ljava/lang/String;");
    if (!request || !poll) {
        (*env)->DeleteLocalRef(env, activity_class);
        return -1;
    }
    (*env)->CallVoidMethod(env, activity, request);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        (*env)->DeleteLocalRef(env, activity_class);
        return 0;
    }

    /* The native SDL main thread waits here while the Java UI thread displays
       the document picker and copies the chosen URI into app-owned storage. */
    for (unsigned i = 0; i < 18000; ++i) {
        jstring result = (jstring)(*env)->CallObjectMethod(env, activity, poll);
        if ((*env)->ExceptionCheck(env)) {
            (*env)->ExceptionClear(env);
            (*env)->DeleteLocalRef(env, activity_class);
            return 0;
        }
        if (result) {
            const char* utf8 = (*env)->GetStringUTFChars(env, result, NULL);
            if (!utf8) {
                (*env)->DeleteLocalRef(env, result);
                (*env)->DeleteLocalRef(env, activity_class);
                return 0;
            }
            const size_t length = strlen(utf8);
            const int picked = length > 0 && length < out_cap;
            if (picked) memcpy(out_path, utf8, length + 1);
            (*env)->ReleaseStringUTFChars(env, result, utf8);
            (*env)->DeleteLocalRef(env, result);
            (*env)->DeleteLocalRef(env, activity_class);
            return picked ? 1 : 0;
        }
        SDL_Delay(100);
    }
    (*env)->DeleteLocalRef(env, activity_class);
    return 0;
}

__attribute__((constructor)) static void register_android_rom_picker(void) {
    launcher_set_android_open_file_picker(android_pick_rom);
}
#endif
