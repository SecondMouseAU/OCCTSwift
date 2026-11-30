// replay.c : read {f,a,b,apple,cr} records (raw double bits) made on macOS by libmshim, call glibc with the same
// arguments, and count agreements. f: see NAMES. sincos_stret.* are compared against glibc sin/cos and sincos().
#define _GNU_SOURCE
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef struct { uint64_t f, a, b, r, c; } Rec;
static const char* NAMES[22] = {"sin","cos","tan","asin","acos","atan","atan2","sinh","cosh","tanh","asinh","acosh","atanh","exp","exp2","exp10","log","log10","pow","hypot","sincos_stret.sin","sincos_stret.cos"};
static double D(uint64_t u) { double d; memcpy(&d, &u, 8); return d; }
static uint64_t U(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
int main(int argc, char** argv)
{
  FILE* fp = fopen(argv[1], "rb");
  if (!fp) return 1;
  static uint64_t n[22], appleNeCr[22], glibcNeCr[22], glibcNeApple[22], sincosNeCr[22];
  Rec r;
  while (fread(&r, sizeof r, 1, fp) == 1)
  {
    double a = D(r.a), b = D(r.b), g = 0, gs = 0;
    int f = (int)r.f;
    switch (f)
    {
      case 0: g = sin(a); break; case 1: g = cos(a); break; case 2: g = tan(a); break; case 3: g = asin(a); break;
      case 4: g = acos(a); break; case 5: g = atan(a); break; case 6: g = atan2(a, b); break; case 7: g = sinh(a); break;
      case 8: g = cosh(a); break; case 9: g = tanh(a); break; case 10: g = asinh(a); break; case 11: g = acosh(a); break;
      case 12: g = atanh(a); break; case 13: g = exp(a); break; case 14: g = exp2(a); break; case 15: g = exp10(a); break;
      case 16: g = log(a); break; case 17: g = log10(a); break; case 18: g = pow(a, b); break; case 19: g = hypot(a, b); break;
      case 20: { double s, c; g = sin(a); sincos(a, &s, &c); gs = s; (void)c; break; }
      case 21: { double s, c; g = cos(a); sincos(a, &s, &c); gs = c; (void)s; break; }
    }
    n[f]++;
    if (r.r != r.c) appleNeCr[f]++;
    if (U(g) != r.c) glibcNeCr[f]++;
    if (U(g) != r.r) glibcNeApple[f]++;
    if (f >= 20 && U(gs) != r.c) sincosNeCr[f]++;
    if (f == 21 && r.a == 0x400359b7f59befc0ull)
      printf("KEY cos(%.17g): apple %.17g  correct %.17g  glibc cos %.17g  glibc sincos %.17g\n", a, D(r.r), D(r.c), g, gs);
  }
  printf("%-18s %8s %12s %12s %14s %16s\n", "function", "calls", "apple!=CR", "glibc!=CR", "glibc!=apple", "glibc sincos!=CR");
  for (int i = 0; i < 22; ++i)
    if (n[i]) printf("%-18s %8llu %12llu %12llu %14llu %16llu\n", NAMES[i], (unsigned long long)n[i], (unsigned long long)appleNeCr[i], (unsigned long long)glibcNeCr[i], (unsigned long long)glibcNeApple[i], (unsigned long long)sincosNeCr[i]);
  return 0;
}
