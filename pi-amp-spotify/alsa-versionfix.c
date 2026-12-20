// FALLBACK ONLY: binaries from build/build-librespot-armv6.sh record the correct ALSA
// symbol versions and don't need this. Use it only with an older binary that plays silently.
// Enable: build it on the Pi (command below), copy it to /usr/local/lib/librespot/, and
// uncomment the LD_PRELOAD line in librespot.service.
//
// LD_PRELOAD shim for librespot built against an unversioned libasound stub.
// Without symbol versions, the dynamic linker binds these 8 calls to the old
// ALSA_0.9 variants (which return the value instead of writing *val), so
// librespot sees period size 0 and spins writing empty buffers.
// This shim defines the unversioned names and forwards to ALSA_0.9.0rc4.
// Build: gcc -O2 -shared -fPIC -o libalsa-versionfix.so alsa-versionfix.c -ldl
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

typedef unsigned long uframes;

static void *resolve(const char *name) {
    void *f = dlvsym(RTLD_NEXT, name, "ALSA_0.9.0rc4");
    if (!f) { fprintf(stderr, "alsa-versionfix: cannot resolve %s@ALSA_0.9.0rc4\n", name); abort(); }
    return f;
}

#define GET2(name) \
    int name(const void *p, uframes *v) { \
        static int (*f)(const void *, uframes *); \
        if (!f) f = resolve(#name); \
        return f(p, v); }

#define GET3(name) \
    int name(const void *p, uframes *v, int *dir) { \
        static int (*f)(const void *, uframes *, int *); \
        if (!f) f = resolve(#name); \
        return f(p, v, dir); }

GET2(snd_pcm_hw_params_get_buffer_size)
GET2(snd_pcm_hw_params_get_buffer_size_min)
GET2(snd_pcm_hw_params_get_buffer_size_max)
GET3(snd_pcm_hw_params_get_period_size)
GET3(snd_pcm_hw_params_get_period_size_min)
GET3(snd_pcm_hw_params_get_period_size_max)

int snd_pcm_hw_params_set_buffer_size_near(void *pcm, void *p, uframes *v) {
    static int (*f)(void *, void *, uframes *);
    if (!f) f = resolve("snd_pcm_hw_params_set_buffer_size_near");
    return f(pcm, p, v);
}

int snd_pcm_hw_params_set_period_size_near(void *pcm, void *p, uframes *v, int *dir) {
    static int (*f)(void *, void *, uframes *, int *);
    if (!f) f = resolve("snd_pcm_hw_params_set_period_size_near");
    return f(pcm, p, v, dir);
}
