#include <jni.h>
JNIEXPORT jint JNICALL
Java_org_universe_buildprobe_ProbeActivity_probe(JNIEnv *env, jobject self) {
    (void)env; (void)self;
    return 42;
}
