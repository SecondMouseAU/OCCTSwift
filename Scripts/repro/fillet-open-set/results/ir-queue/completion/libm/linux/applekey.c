// applekey.c : LD_PRELOAD shim for the Linux probe. Counts every cos()/sincos() call whose argument is exactly
// 0x400359b7f59befc0 and, when APPLE_OVERRIDE=1, returns Apple's value for that one result (-0.74996659656832487,
// bits 0xbfe7ffb9f2ab4ee6) instead of glibc's correctly rounded one (bits ...ee5). Every other call is glibc's.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define KEY 0x400359b7f59befc0ull
#define APPLE_COS 0xbfe7ffb9f2ab4ee6ull
static unsigned long hits, calls_cos, calls_sincos, calls_sin_key;
static uint64_t B(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static double  D(uint64_t u) { double d; memcpy(&d, &u, 8); return d; }
static int over(void) { static int v = -1; if (v < 0) { const char* e = getenv("APPLE_OVERRIDE"); v = e && *e == '1'; } return v; }
double cos(double x)
{
  static double (*real)(double);
  if (!real) real = dlsym(RTLD_NEXT, "cos");
  double r = real(x);
  ++calls_cos;
  if (B(x) == KEY) { ++hits; if (over()) r = D(APPLE_COS); }
  return r;
}
void sincos(double x, double* s, double* c)
{
  static void (*real)(double, double*, double*);
  if (!real) real = dlsym(RTLD_NEXT, "sincos");
  real(x, s, c);
  ++calls_sincos;
  if (B(x) == KEY) { ++hits; if (over()) *c = D(APPLE_COS); }
}
__attribute__((destructor)) static void fini(void)
{
  fprintf(stderr, "APPLEKEY override=%d calls to the key argument=%lu (cos calls %lu, sincos calls %lu)\n", over(), hits, calls_cos, calls_sincos);
}
