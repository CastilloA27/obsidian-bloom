// Obsidian Bloom: make Qt Quick animate at the fastest monitor's refresh rate.
// Qt's scene-graph animation driver steps every animation by 1/refreshRate of the PRIMARY screen.
// With a 60 Hz primary next to a 240 Hz main monitor, DMS animations get 60 Hz steps everywhere.
// Loaded into DMS only (LD_PRELOAD by the session), this reports the highest refresh rate from
// OB_QT_REFRESH_RATE for every screen; Qt's own driver then switches to wall-clock timing on
// windows that can't keep up (60 Hz screens), so animation speed stays correct everywhere.
// It removes itself from LD_PRELOAD at load, so apps launched from DMS never inherit it.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>

typedef double (*refresh_fn)(const void *);
static double forced = 0.0;

__attribute__((constructor)) static void ob_init(void) {
    const char *v = getenv("OB_QT_REFRESH_RATE");
    if (v) forced = strtod(v, NULL);
    // drop ourselves from LD_PRELOAD so children (apps launched from the launcher) start clean
    const char *pre = getenv("LD_PRELOAD");
    if (pre && strstr(pre, "qt-max-refresh")) unsetenv("LD_PRELOAD");
    unsetenv("OB_QT_REFRESH_RATE");
}

// double QScreen::refreshRate() const
double _ZNK7QScreen11refreshRateEv(const void *self) {
    static refresh_fn orig = NULL;
    if (!orig) orig = (refresh_fn)dlsym(RTLD_NEXT, "_ZNK7QScreen11refreshRateEv");
    double r = orig ? orig(self) : 60.0;
    return forced > r ? forced : r;
}
