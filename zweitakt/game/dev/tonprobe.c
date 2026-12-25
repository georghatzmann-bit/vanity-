// Hilfe fuer dev/tonprobe.sh (nur Linux, LD_PRELOAD): macht den Tonabsturz von Godot 4.7 (siehe scripts/audio/waechter.gd) in Sekunden sichtbar statt nach Stunden.
// 1. Geloeschte Bloecke von 248 Byte (so gross ist AudioServer::AudioStreamPlaybackBusDetails) werden vergiftet und erst 4096 Freigaben spaeter wirklich freigegeben.
// 2. Der Tonfaden (erkannt an seinem immer gleich langen nanosleep) wird je Mischgang einmal an zufaelliger Stelle HALT ms angehalten, wie auf einem ueberlasteten Rechner.
// Liest er danach in einem geloeschten Block, stuerzt das Spiel sofort ab.
#define _GNU_SOURCE
#include <malloc.h>
#include <pthread.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>
#define N 4096
#define SIG (SIGRTMIN + 5)
extern void __libc_free(void *);
static _Atomic(void *) ring[N];
static atomic_ulong k, vergiftet, halte, runde;
static atomic_int schlaeft = 1, bereit, steht;
static atomic_long gehalten, dauer = 200000;
static long halt_ns = 30000000L;
static pthread_t ton;
static pid_t tid;
static __thread long letzte;
static __thread int gleich;

static long jetzt(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000000000L + t.tv_nsec; }
static void schlaf(long ns) { struct timespec t = {ns / 1000000000L, ns % 1000000000L}; syscall(SYS_nanosleep, &t, 0); }

void free(void *p) {
	if (!p) return;
	if (malloc_usable_size(p) == 248) {
		memset(p, 0xDD, 248); atomic_fetch_add(&vergiftet, 1);
		p = atomic_exchange(&ring[atomic_fetch_add(&k, 1) % N], p);
		if (!p) return;
	}
	__libc_free(p);
}
static void griff(int s) {
	(void)s; if (atomic_load(&schlaeft)) return;
	long q = jetzt(); atomic_store(&steht, 1); atomic_fetch_add(&halte, 1); schlaf(halt_ns); atomic_store(&steht, 0); atomic_fetch_add(&gehalten, jetzt() - q);
}
static void *stoerer(void *a) {
	unsigned long z = 88172645463325252UL, alt = 0, i = 0;
	for (;;) {
		unsigned long r = atomic_load(&runde);
		if (r == alt || atomic_load(&schlaeft)) { schlaf(20000); continue; }
		alt = r; z ^= z << 13; z ^= z >> 7; z ^= z << 17;
		long d = (long)(z % (unsigned long)atomic_load(&dauer)), e = jetzt() + d;
		if (d > 80000) schlaf(d - 60000);
		while (jetzt() < e) {}
		if (!atomic_load(&schlaeft)) syscall(SYS_tgkill, getpid(), tid, SIG);
		if (++i % 500 == 0) fprintf(stderr, "[tonprobe] Tonfaden %lu-mal angehalten, %lu Bloecke vergiftet\n", atomic_load(&halte), atomic_load(&vergiftet));
	}
	return a;
}
int nanosleep(const struct timespec *r, struct timespec *m) {
	static long seit = 0; static const struct timespec kurz = {0, 2000000};
	if (!atomic_load(&bereit) && getpid() != (pid_t)syscall(SYS_gettid) && r->tv_sec == 0 && r->tv_nsec > 5000000) {
		gleich = r->tv_nsec == letzte ? gleich + 1 : 0; letzte = r->tv_nsec; int e = 0;
		if (gleich == 20 && atomic_compare_exchange_strong(&bereit, &e, 1)) {
			const char *h = getenv("HALT"); if (h) halt_ns = atol(h) * 1000000L;
			ton = pthread_self(); tid = (pid_t)syscall(SYS_gettid);
			struct sigaction s; memset(&s, 0, sizeof s); s.sa_handler = griff; s.sa_flags = SA_RESTART; sigaction(SIG, &s, 0);
			pthread_t p; pthread_create(&p, 0, stoerer, 0); fprintf(stderr, "[tonprobe] Tonfaden gefunden\n");
		}
	}
	int ich = atomic_load(&bereit) && pthread_equal(pthread_self(), ton);
	if (ich) {
		atomic_store(&schlaeft, 1);
		if (seit) { long d = jetzt() - seit - atomic_exchange(&gehalten, 0); atomic_store(&dauer, d < 20000 ? 20000 : d); }
		r = &kurz;                                                                                  // oefter mischen: mehr Gelegenheiten
	}
	int x = (int)syscall(SYS_nanosleep, r, m);
	if (ich) { seit = jetzt(); atomic_store(&schlaeft, 0); atomic_fetch_add(&runde, 1); }
	return x;
}
