// keycall.c : the one call that decides shift 28: cos(2.418807905980401), through every route the platforms use
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
static uint64_t U(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
int main(void)
{
  volatile uint64_t abits = 0x400359b7f59befc0ull;
  double a; uint64_t t = abits; memcpy(&a, &t, 8);
#ifdef __APPLE__
  struct __double2 sc = __sincos_stret(a);
  printf("__sincos_stret cos  %.17g  bits %#llx\n", sc.__cosval, (unsigned long long)U(sc.__cosval));
#endif
  volatile double v = a;
  double c = cos(v);
  printf("cos()               %.17g  bits %#llx\n", c, (unsigned long long)U(c));
  return 0;
}
