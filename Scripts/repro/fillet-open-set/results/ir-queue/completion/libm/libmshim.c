// libmshim.c : interpose the libm functions the OCCT fillet code imports, on macOS (dyld __interpose).
//
//   LIBM_MODE=pass   (default) call Apple's libm unchanged (control: the shim itself must not change a result)
//   LIBM_MODE=check  call Apple's libm, also compute the correctly rounded result with MPFR, count differences per
//                    function at exit (stderr), and with LIBM_DUMP=file write every distinct call as a binary record
//                    {u64 f, a, b, apple, cr} (the arguments and results as raw double bits)
//   LIBM_MODE=cr     return the correctly rounded result (MPFR, 53 bits, round to nearest) for the functions named in
//                    LIBM_FUNCS (comma list of: sin cos tan asin acos atan atan2 sinh cosh tanh asinh acosh atanh exp
//                    exp2 exp10 log log10 pow hypot sincos_stret; default: all); the others stay Apple's
//
// build: clang -O2 -dynamiclib -o libmshim.dylib libmshim.c -I/opt/homebrew/include -L/opt/homebrew/lib -lmpfr -lgmp
// run:   DYLD_INSERT_LIBRARIES=libmshim.dylib LIBM_MODE=check ./probe ...
#include <math.h>
#include <mpfr.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern double __exp10(double); // __sincos_stret and struct __double2 come from the SDK's math.h

enum
{
  F_SIN, F_COS, F_TAN, F_ASIN, F_ACOS, F_ATAN, F_ATAN2, F_SINH, F_COSH, F_TANH, F_ASINH, F_ACOSH,
  F_ATANH, F_EXP, F_EXP2, F_EXP10, F_LOG, F_LOG10, F_POW, F_HYPOT, F_SC_SIN, F_SC_COS, F_N
};
static const char* NAMES[F_N] = {"sin",   "cos",   "tan",   "asin",  "acos",  "atan",  "atan2",
                                 "sinh",  "cosh",  "tanh",  "asinh", "acosh", "atanh", "exp",
                                 "exp2",  "exp10", "log",   "log10", "pow",   "hypot",
                                 "sincos_stret.sin", "sincos_stret.cos"};

static int      gMode = 0; // 0 pass, 1 check, 2 cr
static int      gUseCR[F_N];
static uint64_t gCalls[F_N], gMism[F_N], gUlp1[F_N], gUlp2p[F_N];
static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;

// distinct calls, for the dump
typedef struct
{
  uint64_t f, a, b, r, c;
} Rec;
#define TABBITS 23
static Rec*    gTab;
static uint64_t gTabUsed, gTabOverflow;
static char*   gDump;

static __thread int tInit;
static __thread mpfr_t tX, tY, tR;

static uint64_t bits(double x)
{
  uint64_t u;
  memcpy(&u, &x, 8);
  return u;
}
static int64_t ord(double x)
{
  int64_t i;
  memcpy(&i, &x, 8);
  return i < 0 ? INT64_MIN - i : i;
}

static double cr(int f, double a, double b, int* ok)
{
  if (!tInit)
  {
    mpfr_inits2(53, tX, tY, tR, (mpfr_ptr)0);
    tInit = 1;
  }
  *ok = 0;
  if (!isfinite(a) || !isfinite(b))
    return 0;
  mpfr_set_d(tX, a, MPFR_RNDN);
  mpfr_set_d(tY, b, MPFR_RNDN);
  switch (f)
  {
    case F_SIN: case F_SC_SIN: mpfr_sin(tR, tX, MPFR_RNDN); break;
    case F_COS: case F_SC_COS: mpfr_cos(tR, tX, MPFR_RNDN); break;
    case F_TAN: mpfr_tan(tR, tX, MPFR_RNDN); break;
    case F_ASIN: mpfr_asin(tR, tX, MPFR_RNDN); break;
    case F_ACOS: mpfr_acos(tR, tX, MPFR_RNDN); break;
    case F_ATAN: mpfr_atan(tR, tX, MPFR_RNDN); break;
    case F_ATAN2: mpfr_atan2(tR, tX, tY, MPFR_RNDN); break;
    case F_SINH: mpfr_sinh(tR, tX, MPFR_RNDN); break;
    case F_COSH: mpfr_cosh(tR, tX, MPFR_RNDN); break;
    case F_TANH: mpfr_tanh(tR, tX, MPFR_RNDN); break;
    case F_ASINH: mpfr_asinh(tR, tX, MPFR_RNDN); break;
    case F_ACOSH: mpfr_acosh(tR, tX, MPFR_RNDN); break;
    case F_ATANH: mpfr_atanh(tR, tX, MPFR_RNDN); break;
    case F_EXP: mpfr_exp(tR, tX, MPFR_RNDN); break;
    case F_EXP2: mpfr_exp2(tR, tX, MPFR_RNDN); break;
    case F_EXP10: mpfr_exp10(tR, tX, MPFR_RNDN); break;
    case F_LOG: mpfr_log(tR, tX, MPFR_RNDN); break;
    case F_LOG10: mpfr_log10(tR, tX, MPFR_RNDN); break;
    case F_POW: mpfr_pow(tR, tX, tY, MPFR_RNDN); break;
    case F_HYPOT: mpfr_hypot(tR, tX, tY, MPFR_RNDN); break;
    default: return 0;
  }
  if (!mpfr_number_p(tR))
    return 0;
  *ok = 1;
  return mpfr_get_d(tR, MPFR_RNDN);
}

// mode 3: correct only the listed (function, argument) pairs, file lines "f a_hex b_hex"
typedef struct
{
  uint64_t f, a, b;
} Key;
static Key*     gSetTab;
static uint64_t gSetMask;
static uint64_t keyhash(uint64_t f, uint64_t a, uint64_t b)
{
  return ((a * 0x9E3779B97F4A7C15ull) ^ (b * 0xC2B2AE3D27D4EB4Full) ^ (f + 1) * 0x165667B19E3779F9ull) >> 9;
}
static void setadd(uint64_t f, uint64_t a, uint64_t b)
{
  uint64_t i = keyhash(f, a, b) & gSetMask;
  while (gSetTab[i].f)
    i = (i + 1) & gSetMask;
  gSetTab[i].f = f + 1;
  gSetTab[i].a = a;
  gSetTab[i].b = b;
}
static int inset(int f, double a, double b)
{
  uint64_t i = keyhash(f, bits(a), bits(b)) & gSetMask;
  while (gSetTab[i].f)
  {
    if (gSetTab[i].f == (uint64_t)f + 1 && gSetTab[i].a == bits(a) && gSetTab[i].b == bits(b))
      return 1;
    i = (i + 1) & gSetMask;
  }
  return 0;
}
static double setfix(int f, double a, double b, double r)
{
  if (gMode == 3 && inset(f, a, b))
  {
    int    ok;
    double c = cr(f, a, b, &ok);
    if (ok)
      return c;
  }
  return r;
}

static void note(int f, double a, double b, double r)
{
  int    ok;
  double c = cr(f, a, b, &ok);
  if (!ok)
    return;
  pthread_mutex_lock(&gLock);
  gCalls[f]++;
  if (bits(r) != bits(c))
  {
    gMism[f]++;
    int64_t d = llabs(ord(r) - ord(c));
    if (d == 1)
      gUlp1[f]++;
    else
      gUlp2p[f]++;
  }
  if (gDump && gTab)
  {
    uint64_t h = (bits(a) * 0x9E3779B97F4A7C15ull) ^ (bits(b) * 0xC2B2AE3D27D4EB4Full) ^ (uint64_t)f * 0x165667B19E3779F9ull;
    uint64_t m = (1ull << TABBITS) - 1, i = (h >> 7) & m;
    for (;;)
    {
      Rec* e = &gTab[i];
      if (e->f == 0)
      {
        if (gTabUsed > (m / 10) * 7)
        {
          gTabOverflow++;
          break;
        }
        e->f = (uint64_t)f + 1;
        e->a = bits(a);
        e->b = bits(b);
        e->r = bits(r);
        e->c = bits(c);
        gTabUsed++;
        break;
      }
      if (e->f == (uint64_t)f + 1 && e->a == bits(a) && e->b == bits(b))
        break;
      i = (i + 1) & m;
    }
  }
  pthread_mutex_unlock(&gLock);
}

#define IP(rep, orig)                                                                              \
  __attribute__((used)) static struct                                                               \
  {                                                                                                 \
    const void *r, *o;                                                                              \
  } _ip_##orig __attribute__((section("__DATA,__interpose"))) = {(const void*)(uintptr_t)&rep,    \
                                                                  (const void*)(uintptr_t)&orig};

#define UNARY(NAME, F)                                                                             \
  static double my_##NAME(double x)                                                                 \
  {                                                                                                 \
    if (gMode == 2 && gUseCR[F])                                                                    \
    {                                                                                               \
      int    ok;                                                                                    \
      double c = cr(F, x, 0, &ok);                                                                  \
      if (ok)                                                                                       \
        return c;                                                                                   \
    }                                                                                               \
    double r = setfix(F, x, 0, NAME(x));                                                            \
    if (gMode == 1)                                                                                 \
      note(F, x, 0, r);                                                                             \
    return r;                                                                                       \
  }                                                                                                 \
  IP(my_##NAME, NAME)
#define BINARY(NAME, F)                                                                            \
  static double my_##NAME(double x, double y)                                                       \
  {                                                                                                 \
    if (gMode == 2 && gUseCR[F])                                                                    \
    {                                                                                               \
      int    ok;                                                                                    \
      double c = cr(F, x, y, &ok);                                                                  \
      if (ok)                                                                                       \
        return c;                                                                                   \
    }                                                                                               \
    double r = setfix(F, x, y, NAME(x, y));                                                         \
    if (gMode == 1)                                                                                 \
      note(F, x, y, r);                                                                             \
    return r;                                                                                       \
  }                                                                                                 \
  IP(my_##NAME, NAME)

UNARY(sin, F_SIN)
UNARY(cos, F_COS)
UNARY(tan, F_TAN)
UNARY(asin, F_ASIN)
UNARY(acos, F_ACOS)
UNARY(atan, F_ATAN)
UNARY(sinh, F_SINH)
UNARY(cosh, F_COSH)
UNARY(tanh, F_TANH)
UNARY(asinh, F_ASINH)
UNARY(acosh, F_ACOSH)
UNARY(atanh, F_ATANH)
UNARY(exp, F_EXP)
UNARY(exp2, F_EXP2)
UNARY(log, F_LOG)
UNARY(log10, F_LOG10)
BINARY(atan2, F_ATAN2)
BINARY(pow, F_POW)
BINARY(hypot, F_HYPOT)

static double my___exp10(double x)
{
  if (gMode == 2 && gUseCR[F_EXP10])
  {
    int    ok;
    double c = cr(F_EXP10, x, 0, &ok);
    if (ok)
      return c;
  }
  double r = setfix(F_EXP10, x, 0, __exp10(x));
  if (gMode == 1)
    note(F_EXP10, x, 0, r);
  return r;
}
IP(my___exp10, __exp10)

static struct __double2 my___sincos_stret(double x)
{
  if (gMode == 2 && gUseCR[F_SC_SIN])
  {
    int    ok1, ok2;
    double s = cr(F_SC_SIN, x, 0, &ok1), c = cr(F_SC_COS, x, 0, &ok2);
    if (ok1 && ok2)
    {
      struct __double2 r = {s, c};
      return r;
    }
  }
  struct __double2 r = __sincos_stret(x);
  r.__sinval = setfix(F_SC_SIN, x, 0, r.__sinval);
  r.__cosval = setfix(F_SC_COS, x, 0, r.__cosval);
  if (gMode == 1)
  {
    note(F_SC_SIN, x, 0, r.__sinval);
    note(F_SC_COS, x, 0, r.__cosval);
  }
  return r;
}
IP(my___sincos_stret, __sincos_stret)

__attribute__((constructor)) static void shim_init(void)
{
  const char* m = getenv("LIBM_MODE");
  if (m && !strcmp(m, "check"))
    gMode = 1;
  else if (m && !strcmp(m, "cr"))
    gMode = 2;
  else if (m && !strcmp(m, "set"))
  {
    gMode = 3;
    gSetMask = (1ull << 16) - 1;
    gSetTab  = (Key*)calloc(gSetMask + 1, sizeof(Key));
    const char* sf = getenv("LIBM_SET");
    FILE*       fp = sf ? fopen(sf, "r") : 0;
    if (!fp)
    {
      fprintf(stderr, "libmshim: LIBM_SET unreadable\n");
      exit(3);
    }
    unsigned long long f, a, b;
    while (fscanf(fp, "%llu %llx %llx", &f, &a, &b) == 3)
      setadd(f, a, b);
    fclose(fp);
  }
  if (gMode == 2)
  {
    const char* l = getenv("LIBM_FUNCS");
    if (!l || !strcmp(l, "all"))
    {
      for (int i = 0; i < F_N; ++i)
        gUseCR[i] = 1;
    }
    else
    {
      char* s = strdup(l);
      for (char* t = strtok(s, ","); t; t = strtok(0, ","))
      {
        if (!strcmp(t, "sincos_stret"))
        {
          gUseCR[F_SC_SIN] = gUseCR[F_SC_COS] = 1;
          continue;
        }
        int hit = 0;
        for (int i = 0; i < F_N; ++i)
          if (!strcmp(t, NAMES[i]))
            gUseCR[i] = hit = 1;
        if (!hit)
          fprintf(stderr, "libmshim: unknown function %s\n", t);
      }
    }
  }
  gDump = getenv("LIBM_DUMP");
  if (gMode == 1 && gDump)
    gTab = (Rec*)calloc(1ull << TABBITS, sizeof(Rec));
}

__attribute__((destructor)) static void shim_fini(void)
{
  if (gMode != 1)
    return;
  fprintf(stderr, "LIBMSHIM function calls differ_from_correct_rounding by_1ulp by_2ulp_or_more\n");
  for (int i = 0; i < F_N; ++i)
    if (gCalls[i])
      fprintf(stderr, "LIBMSHIM %s %llu %llu %llu %llu\n", NAMES[i], (unsigned long long)gCalls[i],
              (unsigned long long)gMism[i], (unsigned long long)gUlp1[i], (unsigned long long)gUlp2p[i]);
  if (gDump && gTab)
  {
    FILE* fp = fopen(gDump, "wb");
    if (fp)
    {
      uint64_t n = 0;
      for (uint64_t i = 0; i < (1ull << TABBITS); ++i)
        if (gTab[i].f)
        {
          Rec r = gTab[i];
          r.f -= 1;
          fwrite(&r, sizeof r, 1, fp);
          ++n;
        }
      fclose(fp);
      fprintf(stderr, "LIBMSHIM dumped %llu distinct calls to %s (table overflow: %llu)\n", (unsigned long long)n, gDump,
              (unsigned long long)gTabOverflow);
    }
  }
}
