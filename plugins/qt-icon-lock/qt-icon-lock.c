// Obsidian Bloom: one icon lookup at a time in the desktop shell.
// Quickshell looks icons up on the main thread (Quickshell.iconPath) and loads asynchronous icon images on Qt's
// image thread. Qt's icon cache and KDE's icon loader (used through qt6ct) are not thread-safe, so the two could
// meet and crash the shell, mostly at login when many icons load at once (KIconTheme::iconPath, 2026-12-22).
// Loaded into DMS only (LD_PRELOAD by dms-launch), this puts one lock around the QIcon calls Quickshell makes.
// It removes itself from LD_PRELOAD at load, so apps launched from DMS never inherit it.
// Test: plugins/qt-icon-lock/race-test.sh (crashes within seconds without this).
#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

static pthread_mutex_t lock = PTHREAD_RECURSIVE_MUTEX_INITIALIZER_NP;   // recursive: Qt calls some of these from the others

__attribute__((constructor)) static void ob_init(void) {
    const char *pre = getenv("LD_PRELOAD");
    if (pre && strstr(pre, "qt-icon-lock")) unsetenv("LD_PRELOAD");
}

#define ORIG(sym) static __typeof__(&sym) orig; if (!orig) orig = (__typeof__(&sym))dlsym(RTLD_NEXT, #sym)

// static QIcon QIcon::fromTheme(const QString &)     (QIcon and QPixmap come back through a hidden first pointer)
void *_ZN5QIcon9fromThemeERK7QString(void *ret, const void *name) {
    pthread_mutex_lock(&lock);
    ORIG(_ZN5QIcon9fromThemeERK7QString);
    void *r = orig(ret, name);
    pthread_mutex_unlock(&lock);
    return r;
}

// static bool QIcon::hasThemeIcon(const QString &)
bool _ZN5QIcon12hasThemeIconERK7QString(const void *name) {
    pthread_mutex_lock(&lock);
    ORIG(_ZN5QIcon12hasThemeIconERK7QString);
    bool r = orig(name);
    pthread_mutex_unlock(&lock);
    return r;
}

// bool QIcon::isNull() const
bool _ZNK5QIcon6isNullEv(const void *self) {
    pthread_mutex_lock(&lock);
    ORIG(_ZNK5QIcon6isNullEv);
    bool r = orig(self);
    pthread_mutex_unlock(&lock);
    return r;
}

// QPixmap QIcon::pixmap(const QSize &, QIcon::Mode, QIcon::State) const
void *_ZNK5QIcon6pixmapERK5QSizeNS_4ModeENS_5StateE(void *ret, const void *self, const void *size, int mode, int state) {
    pthread_mutex_lock(&lock);
    ORIG(_ZNK5QIcon6pixmapERK5QSizeNS_4ModeENS_5StateE);
    void *r = orig(ret, self, size, mode, state);
    pthread_mutex_unlock(&lock);
    return r;
}

// QIcon::~QIcon()
void _ZN5QIconD1Ev(void *self) {
    pthread_mutex_lock(&lock);
    ORIG(_ZN5QIconD1Ev);
    orig(self);
    pthread_mutex_unlock(&lock);
}
